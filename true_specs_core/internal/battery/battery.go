package battery

import (
	"encoding/xml"
	"fmt"
	"io/ioutil"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strconv"
	"strings"
	"time"
	"unicode/utf16"

	"github.com/yusufpapurcu/wmi"
)

// Info contains battery information
type Info struct {
	IsPresent            bool    `json:"isPresent"`
	DesignCapacityWh     float64 `json:"designCapacityWh"`
	FullChargeCapacityWh float64 `json:"fullChargeCapacityWh"`
	CurrentCapacityWh    float64 `json:"currentCapacityWh"`
	WearLevelPct         float64 `json:"wearLevelPct"`
	ChargePercent        int     `json:"chargePercent"`
	Voltage              float64 `json:"voltage"`
	IsCharging           bool    `json:"isCharging"`
	Manufacturer         string  `json:"manufacturer"`
	Chemistry            string  `json:"chemistry"`
	DeviceName           string  `json:"deviceName"`
	SerialNumber         string  `json:"serialNumber"`
	CycleCount           int     `json:"cycleCount,omitempty"`
	IsOEM                bool    `json:"isOEM"`
	OEMStatus            string  `json:"oemStatus"`
	HealthStatus         string  `json:"healthStatus"`
}

// WMI Structs
type batteryStaticData struct {
	DesignedCapacity uint32
	Manufacturer     string
	Chemistry        uint16
	DeviceName       string
	SerialNumber     string
}

type batteryFullChargedCapacity struct {
	FullChargedCapacity uint32
}

type batteryStatus struct {
	Charging          bool
	RemainingCapacity uint32
	Voltage           uint32
}

type win32Battery struct {
	Status                   string
	EstimatedChargeRemaining uint16
	BatteryStatus            uint16
}

// XML Structs for PowerCfg Report
type BatteryReport struct {
	Batteries []struct {
		DesignCapacity     string `xml:"DesignCapacity"`
		FullChargeCapacity string `xml:"FullChargeCapacity"`
		CycleCount         string `xml:"CycleCount"`
		Manufacturer       string `xml:"Manufacturer"`
		Chemistry          string `xml:"Chemistry"`
	} `xml:"Batteries>Battery"`
}

// GetInfo fetches battery information via WMI (FR-04) with fallback to powercfg
func GetInfo(params interface{}) (interface{}, error) {
	if runtime.GOOS != "windows" {
		return nil, fmt.Errorf("battery info only supported on Windows")
	}

	info := Info{
		IsPresent: false,
	}

	// Check if battery exists
	var batteries []win32Battery
	err := wmi.Query("SELECT Status, EstimatedChargeRemaining, BatteryStatus FROM Win32_Battery", &batteries)
	if err != nil || len(batteries) == 0 {
		// Try powercfg to be sure? No, usually Win32_Battery is reliable for PRESENCE.
		info.HealthStatus = "No battery detected (Desktop PC?)"
		return info, nil
	}

	info.IsPresent = true
	info.ChargePercent = int(batteries[0].EstimatedChargeRemaining)
	info.IsCharging = batteries[0].BatteryStatus == 2

	// 1. Try WMI
	var staticData []batteryStaticData
	wmi.QueryNamespace("SELECT DesignedCapacity, Manufacturer, Chemistry, DeviceName, SerialNumber FROM BatteryStaticData", &staticData, "root\\WMI")
	if len(staticData) > 0 {
		s := staticData[0]
		info.DesignCapacityWh = float64(s.DesignedCapacity) / 1000.0 // mWh to Wh?
		// Actually WMI DesignedCapacity is usually milliwatt-hours.
		// If it's huge, assume milliwatts. If small, maybe Watts? Standard is mWh.
		info.Manufacturer = cleanString(s.Manufacturer)
		info.Chemistry = chemistryToString(s.Chemistry)
		info.DeviceName = cleanString(s.DeviceName)
		info.SerialNumber = cleanString(s.SerialNumber)
	}

	var fullCap []batteryFullChargedCapacity
	wmi.QueryNamespace("SELECT FullChargedCapacity FROM BatteryFullChargedCapacity", &fullCap, "root\\WMI")
	if len(fullCap) > 0 {
		info.FullChargeCapacityWh = float64(fullCap[0].FullChargedCapacity) / 1000.0
	}

	var curStatus []batteryStatus
	wmi.QueryNamespace("SELECT Charging, RemainingCapacity, Voltage FROM BatteryStatus", &curStatus, "root\\WMI")
	if len(curStatus) > 0 {
		info.IsCharging = curStatus[0].Charging
		info.CurrentCapacityWh = float64(curStatus[0].RemainingCapacity) / 1000.0
		info.Voltage = float64(curStatus[0].Voltage) / 1000.0
	}

	// 2. Fallback to powercfg if capacity is 0
	if info.DesignCapacityWh == 0 || info.FullChargeCapacityWh == 0 {
		pInfo, err := getBatteryInfoFromPowerCfg()
		if err == nil {
			if info.DesignCapacityWh == 0 {
				info.DesignCapacityWh = pInfo.DesignCapacityWh
			}
			if info.FullChargeCapacityWh == 0 {
				info.FullChargeCapacityWh = pInfo.FullChargeCapacityWh
			}
			if info.CycleCount == 0 {
				info.CycleCount = pInfo.CycleCount
			}
			if info.Manufacturer == "" || info.Manufacturer == "Unknown" {
				info.Manufacturer = pInfo.Manufacturer
			}
			// Chemistry override if unknown
			if info.Chemistry == "Unknown" || info.Chemistry == "" {
				info.Chemistry = pInfo.Chemistry
			}
		}
	}

	// Calculate wear level
	if info.DesignCapacityWh > 0 && info.FullChargeCapacityWh > 0 {
		info.WearLevelPct = (1 - (info.FullChargeCapacityWh / info.DesignCapacityWh)) * 100
		if info.WearLevelPct < 0 {
			info.WearLevelPct = 0
		}
	}

	info.IsOEM, info.OEMStatus = checkOEMStatus(info.Manufacturer, info.DeviceName)
	info.HealthStatus = determineHealthStatus(info.WearLevelPct, info.IsOEM)

	return info, nil
}

func getBatteryInfoFromPowerCfg() (Info, error) {
	tempFile := filepath.Join(os.TempDir(), fmt.Sprintf("battery_report_%d.xml", time.Now().UnixNano()))
	defer os.Remove(tempFile)

	// powercfg /batteryreport /xml /output "tempFile"
	cmd := exec.Command("powercfg", "/batteryreport", "/xml", "/output", tempFile)
	// Hide window?
	// cmd.SysProcAttr = &syscall.SysProcAttr{HideWindow: true} // Windows specific
	if err := cmd.Run(); err != nil {
		return Info{}, err
	}

	data, err := ioutil.ReadFile(tempFile)
	if err != nil {
		return Info{}, err
	}

	var report BatteryReport
	// Handle UTF-16? Powercfg output might be UTF-16.
	// Initial check: if data starts with FF FE, decode.
	// Usually Go's xml decoder handles UTF-8.
	// If it's UTF-16, we need to decode. Powercfg XML is usually UTF-16LE.

	decodedData := string(data)
	if len(data) > 2 && data[0] == 0xFF && data[1] == 0xFE {
		// Simple UTF-16LE to UTF-8 conversion
		u16 := make([]uint16, len(data)/2)
		for i := 0; i < len(data)/2; i++ {
			u16[i] = uint16(data[i*2]) | (uint16(data[i*2+1]) << 8)
		}
		decodedData = string(utf16Decode(u16))
	} else if len(data) > 3 && data[0] == 0xEF && data[1] == 0xBB {
		// UTF-8 BOM
		decodedData = string(data[3:])
	}

	// Remove namespace to simplify parsing
	decodedData = strings.ReplaceAll(decodedData, "xmlns=\"http://schemas.microsoft.com/battery/2012\"", "")

	if err := xml.Unmarshal([]byte(decodedData), &report); err != nil {
		return Info{}, err
	}

	info := Info{}
	if len(report.Batteries) > 0 {
		b := report.Batteries[0]
		// Parse numbers (strings like "52000" or "52,000")
		dc := parsePowerCfgNum(b.DesignCapacity)
		fcc := parsePowerCfgNum(b.FullChargeCapacity)

		info.DesignCapacityWh = dc / 1000.0 // mWh -> Wh
		info.FullChargeCapacityWh = fcc / 1000.0
		info.CycleCount = int(parsePowerCfgNum(b.CycleCount))
		info.Manufacturer = b.Manufacturer
		info.Chemistry = b.Chemistry
	}
	return info, nil
}

func parsePowerCfgNum(s string) float64 {
	s = strings.ReplaceAll(s, ",", "")
	s = strings.TrimSpace(s)
	if val, err := strconv.ParseFloat(s, 64); err == nil {
		return val
	}
	return 0
}

func utf16Decode(u []uint16) []rune {
	return utf16.Decode(u)
}

// checkOEMStatus detects if battery is aftermarket/non-OEM
func checkOEMStatus(manufacturer, deviceName string) (bool, string) {
	oemManufacturers := []string{
		"DELL", "HP", "LENOVO", "ASUS", "ACER", "MSI", "SAMSUNG", "LG",
		"SONY", "TOSHIBA", "APPLE", "MICROSOFT", "SMP", "SANYO", "PANASONIC",
		"LGC", "SIMPLO", "CELXPERT", "DYNAPACK", "SWD", "MURATA",
	}

	suspiciousPatterns := []string{
		"GENERIC", "REPLACEMENT", "COMPATIBLE", "AFTERMARKET", "OEM", "COPY",
	}

	mfg := strings.ToUpper(manufacturer)
	name := strings.ToUpper(deviceName)

	for _, pattern := range suspiciousPatterns {
		if strings.Contains(mfg, pattern) || strings.Contains(name, pattern) {
			return false, "Possible aftermarket battery detected"
		}
	}

	for _, oem := range oemManufacturers {
		if strings.Contains(mfg, oem) {
			return true, "OEM battery verified"
		}
	}

	if manufacturer == "" || manufacturer == "Unknown" {
		return false, "Battery manufacturer unknown"
	}

	return true, "Battery manufacturer recognized"
}

func determineHealthStatus(wearLevel float64, isOEM bool) string {
	if wearLevel > 50 {
		return "Critical"
	} else if wearLevel > 30 {
		return "Warning"
	} else if wearLevel > 15 {
		return "Fair"
	}

	if !isOEM {
		return "Warning"
	}

	return "Good"
}

func chemistryToString(chemistry uint16) string {
	switch chemistry {
	case 1:
		return "Other"
	case 2:
		return "Unknown"
	case 3:
		return "Lead Acid"
	case 4:
		return "Nickel Cadmium"
	case 5:
		return "Nickel Metal Hydride"
	case 6:
		return "Lithium Ion"
	case 7:
		return "Zinc-air"
	case 8:
		return "Lithium Polymer"
	default:
		return fmt.Sprintf("Unknown (%d)", chemistry)
	}
}

func cleanString(s string) string {
	result := ""
	for _, c := range s {
		if c != 0 && c >= 32 && c <= 126 {
			result += string(c)
		}
	}
	return strings.TrimSpace(result)
}
