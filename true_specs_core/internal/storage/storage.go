package storage

import (
	"fmt"
	"runtime"
	"strings"

	"github.com/yusufpapurcu/wmi"
)

// Info contains storage information for all drives
type Info struct {
	Drives       []DriveInfo `json:"drives"`
	HealthStatus string      `json:"healthStatus"`
}

// DriveInfo contains info about a single storage drive
type DriveInfo struct {
	Model         string   `json:"model"`
	SerialNumber  string   `json:"serialNumber"`
	InterfaceType string   `json:"interfaceType"`
	MediaType     string   `json:"mediaType"`
	SizeGB        float64  `json:"sizeGB"`
	HealthScore   int      `json:"healthScore"`
	PowerOnHours  int      `json:"powerOnHours"`
	PowerOnDays   int      `json:"powerOnDays"`
	Temperature   int      `json:"temperature,omitempty"`
	WearLevelPct  int      `json:"wearLevelPct,omitempty"`
	BadSectors    int      `json:"badSectors,omitempty"`
	SMARTStatus   string   `json:"smartStatus"`
	FirmwareRev   string   `json:"firmwareRev"`
	MountPoints   []string `json:"mountPoints"` // e.g. ["C:", "D:"]
}

// MSFT_PhysicalDisk WMI class structure (Namespace: Root\Microsoft\Windows\Storage)
type msftPhysicalDisk struct {
	Model           string
	SerialNumber    string
	MediaType       uint16 // 3=HDD, 4=SSD, 5=SCM
	BusType         uint16 // 11=SATA, 17=NVMe, 7=USB
	Size            uint64
	FirmwareVersion string
	HealthStatus    uint16 // 0=Healthy
	DeviceId        string
}

// MSFT_StorageReliabilityCounter WMI class
type msftStorageReliabilityCounter struct {
	DeviceId           string
	Wear               uint8
	TemperatureCelsius uint32
}

// Win32_DiskDrive WMI class structure
type win32DiskDrive struct {
	DeviceID         string
	Model            string
	SerialNumber     string
	InterfaceType    string
	MediaType        string
	Size             uint64
	FirmwareRevision string
	Status           string
}

// Structures for Drive Letter Mapping
type win32DiskDriveToDiskPartition struct {
	Antecedent string
	Dependent  string
}

type win32LogicalDiskToPartition struct {
	Antecedent string
	Dependent  string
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

	// Build Partition maps first
	physToMounts := getPhysicalToLogicalMap()

	drives := make([]DriveInfo, 0)
	overallHealth := "Good"

	// 1. Try modern MSFT_PhysicalDisk first (Windows 8+)
	var physicalDisks []msftPhysicalDisk
	queryMsft := "SELECT Model, SerialNumber, MediaType, BusType, Size, FirmwareVersion, HealthStatus, DeviceId FROM MSFT_PhysicalDisk"
	errMsft := wmi.QueryNamespace(queryMsft, &physicalDisks, "ROOT\\Microsoft\\Windows\\Storage")

	// 1a. Fetch Reliability Counters
	var reliability []msftStorageReliabilityCounter
	relMap := make(map[string]msftStorageReliabilityCounter)
	// Best effort query
	wmi.QueryNamespace("SELECT DeviceId, Wear, TemperatureCelsius FROM MSFT_StorageReliabilityCounter", &reliability, "ROOT\\Microsoft\\Windows\\Storage")
	for _, r := range reliability {
		relMap[r.DeviceId] = r
	}

	if errMsft == nil && len(physicalDisks) > 0 {
		for _, d := range physicalDisks {
			mediaType := "Unknown"
			switch d.MediaType {
			case 3:
				mediaType = "HDD"
			case 4:
				mediaType = "SSD"
			case 5:
				mediaType = "SCM"
			default:
				mediaType = "Unspecified"
			}

			if d.BusType == 17 { // NVMe
				mediaType = "NVMe SSD"
			} else if d.BusType == 7 { // USB
				mediaType = "USB"
			}

			health := 100
			if d.HealthStatus != 0 {
				health = 50
				overallHealth = "Warning"
			}

			// Enrichment from Reliability Counters
			temp := 0
			wearUsed := 0
			if rel, ok := relMap[d.DeviceId]; ok {
				if rel.Wear > 0 {
					wearUsed = int(rel.Wear)
					health = 100 - wearUsed
				}
				if rel.TemperatureCelsius > 0 {
					temp = int(rel.TemperatureCelsius)
				}
			}

			serial := cleanSerial(d.SerialNumber)

			// Map DeviceId (e.g. "0") to logical drives
			mountPoints := physToMounts[d.DeviceId]

			drive := DriveInfo{
				Model:         d.Model,
				SerialNumber:  serial,
				InterfaceType: fmt.Sprintf("%d", d.BusType),
				MediaType:     mediaType,
				SizeGB:        float64(d.Size) / (1024 * 1024 * 1024),
				FirmwareRev:   d.FirmwareVersion,
				SMARTStatus:   healthStatusToString(d.HealthStatus),
				HealthScore:   health,
				PowerOnHours:  0, // Would need MSFT_PhysicalDiskToStorageReliabilityCounter.PowerOnHours
				PowerOnDays:   0,
				MountPoints:   mountPoints,
				Temperature:   temp,
				WearLevelPct:  wearUsed,
			}

			drives = append(drives, drive)
		}
	} else {
		// 2. Fallback to Win32_DiskDrive (Legacy)
		var disks []win32DiskDrive
		query := "SELECT DeviceID, Model, SerialNumber, InterfaceType, MediaType, Size, FirmwareRevision, Status FROM Win32_DiskDrive"

		err := wmi.Query(query, &disks)
		if err != nil {
			return nil, fmt.Errorf("WMI query failed: %w", err)
		}

		for _, d := range disks {
			// DeviceID usually "\\.\PHYSICALDRIVE0"
			// Extract index "0"
			idx := ""
			parts := strings.Split(d.DeviceID, "PHYSICALDRIVE")
			if len(parts) > 1 {
				idx = parts[1]
			}

			mountPoints := physToMounts[idx]

			drive := DriveInfo{
				Model:         d.Model,
				SerialNumber:  cleanSerial(d.SerialNumber),
				InterfaceType: d.InterfaceType,
				MediaType:     classifyMediaType(d.MediaType, d.InterfaceType),
				SizeGB:        float64(d.Size) / (1024 * 1024 * 1024),
				FirmwareRev:   d.FirmwareRevision,
				SMARTStatus:   d.Status,
				MountPoints:   mountPoints,
			}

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
	}

	return Info{
		Drives:       drives,
		HealthStatus: overallHealth,
	}, nil
}

// getPhysicalToLogicalMap builds map[diskIndex][]driveLetters
func getPhysicalToLogicalMap() map[string][]string {
	// Map: Partition -> DiskIndex
	partToDisk := make(map[string]string)

	var diskToParts []win32DiskDriveToDiskPartition
	wmi.Query("SELECT Antecedent, Dependent FROM Win32_DiskDriveToDiskPartition", &diskToParts)

	for _, link := range diskToParts {
		// Antecedent: ...DeviceID="\\\\.\\PHYSICALDRIVE0"
		// Dependent: ...DeviceID="Disk #0, Partition #1"

		diskIdx := extractProp(link.Antecedent, "PHYSICALDRIVE")

		if diskIdx != "" {
			// Extract partition ID from Dependent
			// Dependent is like `\\WIN-...\root\cimv2:Win32_DiskPartition.DeviceID="Disk #0, Partition #1"`
			// We need the key part `Disk #0, Partition #1` to match LogicalDiskToPartition
			pId := parseDependentId(link.Dependent)
			if pId != "" {
				partToDisk[pId] = diskIdx
			}
		}
	}

	// Map: DiskIndex -> []Letters
	diskToLetters := make(map[string][]string)

	var logToParts []win32LogicalDiskToPartition
	wmi.Query("SELECT Antecedent, Dependent FROM Win32_LogicalDiskToPartition", &logToParts)

	for _, link := range logToParts {
		// Antecedent: ...DeviceID="Disk #0, Partition #1"
		// Dependent: ...DeviceID="C:"

		pId := parseDependentId(link.Antecedent)
		lId := parseDependentId(link.Dependent) // "C:"

		if pId != "" && lId != "" {
			if diskIdx, ok := partToDisk[pId]; ok {
				diskToLetters[diskIdx] = append(diskToLetters[diskIdx], lId)
			}
		}
	}

	return diskToLetters
}

// Helper to parse WMI reference paths
// e.g. `...DeviceID="Disk #0, Partition #1"` -> `Disk #0, Partition #1`
// or `...DeviceID="C:"` -> `C:`
func parseDependentId(s string) string {
	// Look for DeviceID="..."
	parts := strings.Split(s, "DeviceID=\"")
	if len(parts) > 1 {
		val := strings.Split(parts[1], "\"")
		return val[0]
	}
	return ""
}

func extractProp(s, key string) string {
	idx := strings.Index(s, key)
	if idx == -1 {
		return ""
	}
	// Take chars after key until quote or end
	// For PHYSICIALDRIVE0, it's usually inside DeviceID="...PHYSICALDRIVE0"
	// Just simpler to regex match digits after key?
	// For now, simple split logic
	rest := s[idx+len(key):]
	// assume next chars are digits until quote
	res := ""
	for _, c := range rest {
		if c >= '0' && c <= '9' {
			res += string(c)
		} else {
			break
		}
	}
	return res
}

// SMARTData contains S.M.A.R.T. attributes
type SMARTData struct {
	PowerOnHours int
	Temperature  int
	WearLevel    int
	BadSectors   int
}

// getSMARTData attempts to read S.M.A.R.T. data
func getSMARTData(model string) SMARTData {
	var status []msStorageDriverFailurePredictStatus
	query := "SELECT PredictFailure, Reason FROM MSStorageDriver_FailurePredictStatus"
	wmi.Query(query, &status)

	return SMARTData{
		PowerOnHours: 0,
		Temperature:  0,
		WearLevel:    0,
		BadSectors:   0,
	}
}

// calculateHealthScore computes a 0-100 health score
func calculateHealthScore(smart SMARTData, mediaType string) int {
	score := 100
	if smart.BadSectors > 0 {
		score -= smart.BadSectors * 5
		if score < 20 {
			score = 20
		}
	}
	if mediaType == "SSD" && smart.WearLevel > 0 {
		score -= smart.WearLevel / 2
	}
	if smart.PowerOnHours > 40000 {
		score -= 20
	} else if smart.PowerOnHours > 20000 {
		score -= 10
	}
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

func healthStatusToString(status uint16) string {
	switch status {
	case 0:
		return "Healthy"
	case 1:
		return "Warning"
	case 2:
		return "Unhealthy"
	case 5:
		return "Unknown"
	default:
		return "Unknown"
	}
}
