package battery

import (
	"fmt"
	"runtime"
	"strings"

	"github.com/yusufpapurcu/wmi"
)

// Info contains battery information
type Info struct {
	IsPresent           bool    `json:"isPresent"`
	DesignCapacityWh    float64 `json:"designCapacityWh"`
	FullChargeCapacityWh float64 `json:"fullChargeCapacityWh"`
	CurrentCapacityWh   float64 `json:"currentCapacityWh"`
	WearLevelPct        float64 `json:"wearLevelPct"`
	ChargePercent       int     `json:"chargePercent"`
	Voltage             float64 `json:"voltage"`
	IsCharging          bool    `json:"isCharging"`
	Manufacturer        string  `json:"manufacturer"`
	Chemistry           string  `json:"chemistry"`
	DeviceName          string  `json:"deviceName"`
	SerialNumber        string  `json:"serialNumber"`
	CycleCount          int     `json:"cycleCount,omitempty"`
	IsOEM               bool    `json:"isOEM"`
	OEMStatus           string  `json:"oemStatus"`
	HealthStatus        string  `json:"healthStatus"`
}

// BatteryStaticData from WMI 
type batteryStaticData struct {
	DesignedCapacity uint32
	Manufacturer     string
	Chemistry        uint16
	DeviceName       string
	SerialNumber     string
}

// BatteryFullChargedCapacity from WMI
type batteryFullChargedCapacity struct {
	FullChargedCapacity uint32
}

// BatteryStatus from WMI
type batteryStatus struct {
	Charging        bool
	RemainingCapacity uint32
	Voltage         uint32
}

// Win32_Battery WMI class
type win32Battery struct {
	Status                   string
	EstimatedChargeRemaining uint16
	BatteryStatus            uint16
}

// GetInfo fetches battery information via WMI (FR-04)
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
		info.HealthStatus = "No battery detected (Desktop PC?)"
		return info, nil
	}

	info.IsPresent = true
	info.ChargePercent = int(batteries[0].EstimatedChargeRemaining)
	info.IsCharging = batteries[0].BatteryStatus == 2

	// Get static battery data (design capacity, manufacturer)
	var staticData []batteryStaticData
	err = wmi.QueryNamespace("SELECT DesignedCapacity, Manufacturer, Chemistry, DeviceName, SerialNumber FROM BatteryStaticData", &staticData, "root\\WMI")
	if err == nil && len(staticData) > 0 {
		s := staticData[0]
		info.DesignCapacityWh = float64(s.DesignedCapacity) / 1000.0
		info.Manufacturer = cleanString(s.Manufacturer)
		info.Chemistry = chemistryToString(s.Chemistry)
		info.DeviceName = cleanString(s.DeviceName)
		info.SerialNumber = cleanString(s.SerialNumber)
	}

	// Get full charge capacity (current max capacity)
	var fullCap []batteryFullChargedCapacity
	err = wmi.QueryNamespace("SELECT FullChargedCapacity FROM BatteryFullChargedCapacity", &fullCap, "root\\WMI")
	if err == nil && len(fullCap) > 0 {
		info.FullChargeCapacityWh = float64(fullCap[0].FullChargedCapacity) / 1000.0
	}

	// Get current status
	var status []batteryStatus
	err = wmi.QueryNamespace("SELECT Charging, RemainingCapacity, Voltage FROM BatteryStatus", &status, "root\\WMI")
	if err == nil && len(status) > 0 {
		info.IsCharging = status[0].Charging
		info.CurrentCapacityWh = float64(status[0].RemainingCapacity) / 1000.0
		info.Voltage = float64(status[0].Voltage) / 1000.0
	}

	// Calculate wear level
	if info.DesignCapacityWh > 0 && info.FullChargeCapacityWh > 0 {
		info.WearLevelPct = (1 - (info.FullChargeCapacityWh / info.DesignCapacityWh)) * 100
		if info.WearLevelPct < 0 {
			info.WearLevelPct = 0
		}
	}

	// Check if OEM battery (FR-04 Anti-Fraud)
	info.IsOEM, info.OEMStatus = checkOEMStatus(info.Manufacturer, info.DeviceName)

	// Determine health status
	info.HealthStatus = determineHealthStatus(info.WearLevelPct, info.IsOEM)

	return info, nil
}

// checkOEMStatus detects if battery is aftermarket/non-OEM
func checkOEMStatus(manufacturer, deviceName string) (bool, string) {
	// Known OEM battery manufacturers
	oemManufacturers := []string{
		"DELL", "HP", "LENOVO", "ASUS", "ACER", "MSI", "SAMSUNG", "LG",
		"SONY", "TOSHIBA", "APPLE", "MICROSOFT", "SMP", "SANYO", "PANASONIC",
		"LGC", "SIMPLO", "CELXPERT", "DYNAPACK",
	}

	// Suspicious patterns indicating aftermarket batteries
	suspiciousPatterns := []string{
		"GENERIC", "REPLACEMENT", "COMPATIBLE", "AFTERMARKET", "OEM", "COPY",
	}

	mfg := strings.ToUpper(manufacturer)
	name := strings.ToUpper(deviceName)

	// Check for suspicious patterns
	for _, pattern := range suspiciousPatterns {
		if strings.Contains(mfg, pattern) || strings.Contains(name, pattern) {
			return false, "Possible aftermarket battery detected"
		}
	}

	// Check if manufacturer is known OEM
	for _, oem := range oemManufacturers {
		if strings.Contains(mfg, oem) {
			return true, "OEM battery verified"
		}
	}

	// Unknown manufacturer
	if manufacturer == "" {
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
