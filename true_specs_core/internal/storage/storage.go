package storage

import (
	"fmt"
	"runtime"

	"github.com/yusufpapurcu/wmi"
)

// Info contains storage information for all drives
type Info struct {
	Drives       []DriveInfo `json:"drives"`
	HealthStatus string      `json:"healthStatus"`
}

// DriveInfo contains info about a single storage drive
type DriveInfo struct {
	Model          string  `json:"model"`
	SerialNumber   string  `json:"serialNumber"`
	InterfaceType  string  `json:"interfaceType"`
	MediaType      string  `json:"mediaType"`
	SizeGB         float64 `json:"sizeGB"`
	HealthScore    int     `json:"healthScore"`
	PowerOnHours   int     `json:"powerOnHours"`
	PowerOnDays    int     `json:"powerOnDays"`
	Temperature    int     `json:"temperature,omitempty"`
	WearLevelPct   int     `json:"wearLevelPct,omitempty"`
	BadSectors     int     `json:"badSectors,omitempty"`
	SMARTStatus    string  `json:"smartStatus"`
	FirmwareRev    string  `json:"firmwareRev"`
}

// Win32_DiskDrive WMI class structure
type win32DiskDrive struct {
	Model         string
	SerialNumber  string
	InterfaceType string
	MediaType     string
	Size          uint64
	FirmwareRevision string
	Status        string
}

// MSStorageDriver_FailurePredictStatus for S.M.A.R.T. status
type msStorageDriverFailurePredictStatus struct {
	PredictFailure bool
	Reason         uint32
}

// GetInfo fetches storage information via WMI (FR-03)
func GetInfo(params interface{}) (interface{}, error) {
	if runtime.GOOS != "windows" {
		return nil, fmt.Errorf("storage info only supported on Windows")
	}

	var disks []win32DiskDrive
	query := "SELECT Model, SerialNumber, InterfaceType, MediaType, Size, FirmwareRevision, Status FROM Win32_DiskDrive"

	err := wmi.Query(query, &disks)
	if err != nil {
		return nil, fmt.Errorf("WMI query failed: %w", err)
	}

	drives := make([]DriveInfo, 0, len(disks))
	overallHealth := "Good"

	for _, d := range disks {
		drive := DriveInfo{
			Model:         d.Model,
			SerialNumber:  cleanSerial(d.SerialNumber),
			InterfaceType: d.InterfaceType,
			MediaType:     classifyMediaType(d.MediaType, d.InterfaceType),
			SizeGB:        float64(d.Size) / (1024 * 1024 * 1024),
			FirmwareRev:   d.FirmwareRevision,
			SMARTStatus:   d.Status,
		}

		// Get S.M.A.R.T. data
		smartData := getSMARTData(d.Model)
		drive.PowerOnHours = smartData.PowerOnHours
		drive.PowerOnDays = smartData.PowerOnHours / 24
		drive.Temperature = smartData.Temperature
		drive.WearLevelPct = smartData.WearLevel
		drive.BadSectors = smartData.BadSectors
		drive.HealthScore = calculateHealthScore(smartData, drive.MediaType)

		if drive.HealthScore < 50 {
			overallHealth = "Critical"
		} else if drive.HealthScore < 75 && overallHealth == "Good" {
			overallHealth = "Warning"
		}

		drives = append(drives, drive)
	}

	return Info{
		Drives:       drives,
		HealthStatus: overallHealth,
	}, nil
}

// SMARTData contains S.M.A.R.T. attributes
type SMARTData struct {
	PowerOnHours int
	Temperature  int
	WearLevel    int
	BadSectors   int
}

// getSMARTData attempts to read S.M.A.R.T. data
// Note: Full S.M.A.R.T. requires admin rights and specialized drivers
func getSMARTData(model string) SMARTData {
	// Try to get S.M.A.R.T. data via WMI
	// This is a simplified version - full implementation would use
	// MSStorageDriver_ATAPISmartData or call smartctl

	var status []msStorageDriverFailurePredictStatus
	query := "SELECT PredictFailure, Reason FROM MSStorageDriver_FailurePredictStatus"
	
	// This query requires running as admin
	wmi.Query(query, &status)

	// Return default/estimated values for MVP
	// Real implementation would parse actual S.M.A.R.T. attributes
	return SMARTData{
		PowerOnHours: 0,  // Would be attribute 9
		Temperature:  0,  // Would be attribute 194
		WearLevel:    0,  // Would be attribute 177/231 for SSDs
		BadSectors:   0,  // Would be attribute 5
	}
}

// calculateHealthScore computes a 0-100 health score
func calculateHealthScore(smart SMARTData, mediaType string) int {
	score := 100

	// Penalize for bad sectors
	if smart.BadSectors > 0 {
		score -= smart.BadSectors * 5
		if score < 20 {
			score = 20
		}
	}

	// Penalize SSD wear level
	if mediaType == "SSD" && smart.WearLevel > 0 {
		score -= smart.WearLevel / 2
	}

	// Penalize high power-on hours (>40000 hours = ~4.5 years continuous)
	if smart.PowerOnHours > 40000 {
		score -= 20
	} else if smart.PowerOnHours > 20000 {
		score -= 10
	}

	// Penalize high temperature (>50°C)
	if smart.Temperature > 50 {
		score -= (smart.Temperature - 50) * 2
	}

	if score < 0 {
		score = 0
	}

	return score
}

func classifyMediaType(mediaType, interfaceType string) string {
	if interfaceType == "NVMe" {
		return "NVMe SSD"
	}
	if mediaType == "Fixed hard disk media" {
		if interfaceType == "SCSI" || interfaceType == "IDE" {
			return "HDD"
		}
		return "SSD"
	}
	if mediaType == "Removable Media" {
		return "USB"
	}
	return mediaType
}

func cleanSerial(s string) string {
	result := ""
	for _, c := range s {
		if c != 0 && c >= 32 && c <= 126 {
			result += string(c)
		}
	}
	return result
}
