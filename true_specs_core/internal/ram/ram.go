package ram

import (
	"fmt"
	"runtime"

	"github.com/yusufpapurcu/wmi"
)

// Info contains RAM information
type Info struct {
	TotalGB       float64    `json:"totalGB"`
	Sticks        []StickInfo `json:"sticks"`
	IsMismatched  bool       `json:"isMismatched"`
	MismatchIssue string     `json:"mismatchIssue,omitempty"`
	HealthStatus  string     `json:"healthStatus"`
}

// StickInfo contains info about a single RAM stick
type StickInfo struct {
	Manufacturer   string `json:"manufacturer"`
	PartNumber     string `json:"partNumber"`
	SerialNumber   string `json:"serialNumber"`
	CapacityGB     float64 `json:"capacityGB"`
	SpeedMHz       int    `json:"speedMHz"`
	MemoryType     string `json:"memoryType"`
	FormFactor     string `json:"formFactor"`
	BankLabel      string `json:"bankLabel"`
	DeviceLocator  string `json:"deviceLocator"`
}

// Win32_PhysicalMemory WMI class structure
type win32PhysicalMemory struct {
	Manufacturer  string
	PartNumber    string
	SerialNumber  string
	Capacity      uint64
	Speed         uint32
	SMBIOSMemoryType uint32
	FormFactor    uint16
	BankLabel     string
	DeviceLocator string
}

// GetInfo fetches RAM information via WMI (FR-02)
func GetInfo(params interface{}) (interface{}, error) {
	if runtime.GOOS != "windows" {
		return nil, fmt.Errorf("RAM info only supported on Windows")
	}

	var memories []win32PhysicalMemory
	query := "SELECT Manufacturer, PartNumber, SerialNumber, Capacity, Speed, SMBIOSMemoryType, FormFactor, BankLabel, DeviceLocator FROM Win32_PhysicalMemory"

	err := wmi.Query(query, &memories)
	if err != nil {
		return nil, fmt.Errorf("WMI query failed: %w", err)
	}

	if len(memories) == 0 {
		return nil, fmt.Errorf("no RAM found")
	}

	var totalBytes uint64
	sticks := make([]StickInfo, len(memories))
	
	for i, m := range memories {
		totalBytes += m.Capacity
		sticks[i] = StickInfo{
			Manufacturer:  cleanString(m.Manufacturer),
			PartNumber:    cleanString(m.PartNumber),
			SerialNumber:  cleanString(m.SerialNumber),
			CapacityGB:    float64(m.Capacity) / (1024 * 1024 * 1024),
			SpeedMHz:      int(m.Speed),
			MemoryType:    memoryTypeToString(m.SMBIOSMemoryType),
			FormFactor:    formFactorToString(m.FormFactor),
			BankLabel:     m.BankLabel,
			DeviceLocator: m.DeviceLocator,
		}
	}

	info := Info{
		TotalGB:      float64(totalBytes) / (1024 * 1024 * 1024),
		Sticks:       sticks,
		HealthStatus: "Good",
	}

	// Anti-fraud: Check for mismatched RAM sticks
	info.IsMismatched, info.MismatchIssue = checkMismatch(sticks)
	if info.IsMismatched {
		info.HealthStatus = "Warning"
	}

	return info, nil
}

// checkMismatch detects if RAM sticks are mismatched (Anti-Fraud FR-02)
func checkMismatch(sticks []StickInfo) (bool, string) {
	if len(sticks) <= 1 {
		return false, ""
	}

	// Check for speed mismatch
	firstSpeed := sticks[0].SpeedMHz
	for _, s := range sticks[1:] {
		if s.SpeedMHz != firstSpeed {
			return true, fmt.Sprintf("Speed mismatch: %dMHz vs %dMHz", firstSpeed, s.SpeedMHz)
		}
	}

	// Check for manufacturer mismatch
	firstMfg := sticks[0].Manufacturer
	for _, s := range sticks[1:] {
		if s.Manufacturer != firstMfg && s.Manufacturer != "" && firstMfg != "" {
			return true, fmt.Sprintf("Different manufacturers: %s vs %s", firstMfg, s.Manufacturer)
		}
	}

	// Check for type mismatch
	firstType := sticks[0].MemoryType
	for _, s := range sticks[1:] {
		if s.MemoryType != firstType {
			return true, fmt.Sprintf("Type mismatch: %s vs %s", firstType, s.MemoryType)
		}
	}

	return false, ""
}

func cleanString(s string) string {
	// Remove leading/trailing whitespace and null characters
	result := ""
	for _, c := range s {
		if c != 0 && c != ' ' || (len(result) > 0 && result[len(result)-1] != ' ') {
			result += string(c)
		}
	}
	return result
}

func memoryTypeToString(memType uint32) string {
	switch memType {
	case 20:
		return "DDR"
	case 21:
		return "DDR2"
	case 22:
		return "DDR2 FB-DIMM"
	case 24:
		return "DDR3"
	case 26:
		return "DDR4"
	case 30:
		return "LPDDR4"
	case 34:
		return "DDR5"
	case 35:
		return "LPDDR5"
	default:
		return fmt.Sprintf("Unknown (%d)", memType)
	}
}

func formFactorToString(ff uint16) string {
	switch ff {
	case 8:
		return "DIMM"
	case 12:
		return "SODIMM"
	case 13:
		return "SRIMM"
	default:
		return fmt.Sprintf("Unknown (%d)", ff)
	}
}
