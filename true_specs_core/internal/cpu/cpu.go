package cpu

import (
	"fmt"
	"runtime"

	"github.com/yusufpapurcu/wmi"
)

// Info contains CPU information
type Info struct {
	Name             string  `json:"name"`
	Manufacturer     string  `json:"manufacturer"`
	ProcessorID      string  `json:"processorId"`
	Cores            int     `json:"cores"`
	LogicalCores     int     `json:"logicalCores"`
	MaxClockSpeedMHz int     `json:"maxClockSpeedMHz"`
	CurrentClockMHz  int     `json:"currentClockMHz"`
	Architecture     string  `json:"architecture"`
	L2CacheKB        int     `json:"l2CacheKB"`
	L3CacheKB        int     `json:"l3CacheKB"`
	HealthStatus     string  `json:"healthStatus"`
}

// Win32_Processor WMI class structure
type win32Processor struct {
	Name                      string
	Manufacturer              string
	ProcessorId               string
	NumberOfCores             uint32
	NumberOfLogicalProcessors uint32
	MaxClockSpeed             uint32
	CurrentClockSpeed         uint32
	Architecture              uint16
	L2CacheSize               uint32
	L3CacheSize               uint32
}

// GetInfo fetches CPU information via WMI (FR-01)
func GetInfo(params interface{}) (interface{}, error) {
	if runtime.GOOS != "windows" {
		return nil, fmt.Errorf("CPU info only supported on Windows")
	}

	var processors []win32Processor
	query := "SELECT Name, Manufacturer, ProcessorId, NumberOfCores, NumberOfLogicalProcessors, MaxClockSpeed, CurrentClockSpeed, Architecture, L2CacheSize, L3CacheSize FROM Win32_Processor"

	err := wmi.Query(query, &processors)
	if err != nil {
		return nil, fmt.Errorf("WMI query failed: %w", err)
	}

	if len(processors) == 0 {
		return nil, fmt.Errorf("no processor found")
	}

	p := processors[0]

	info := Info{
		Name:             p.Name,
		Manufacturer:     p.Manufacturer,
		ProcessorID:      p.ProcessorId,
		Cores:            int(p.NumberOfCores),
		LogicalCores:     int(p.NumberOfLogicalProcessors),
		MaxClockSpeedMHz: int(p.MaxClockSpeed),
		CurrentClockMHz:  int(p.CurrentClockSpeed),
		Architecture:     archToString(p.Architecture),
		L2CacheKB:        int(p.L2CacheSize),
		L3CacheKB:        int(p.L3CacheSize),
		HealthStatus:     "Good",
	}

	return info, nil
}

func archToString(arch uint16) string {
	switch arch {
	case 0:
		return "x86"
	case 1:
		return "MIPS"
	case 2:
		return "Alpha"
	case 3:
		return "PowerPC"
	case 5:
		return "ARM"
	case 6:
		return "ia64"
	case 9:
		return "x64"
	case 12:
		return "ARM64"
	default:
		return "Unknown"
	}
}
