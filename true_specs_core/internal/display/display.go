package display

import (
	"fmt"
	"runtime"

	"github.com/yusufpapurcu/wmi"
)

// Info contains display and peripheral information
type Info struct {
	Displays     []DisplayInfo `json:"displays"`
	USBDevices   []USBDevice   `json:"usbDevices"`
	HealthStatus string        `json:"healthStatus"`
}

// DisplayInfo contains info about a display
type DisplayInfo struct {
	Name          string `json:"name"`
	Resolution    string `json:"resolution"`
	RefreshRate   int    `json:"refreshRate"`
	BitsPerPixel  int    `json:"bitsPerPixel"`
	IsPrimary     bool   `json:"isPrimary"`
	MonitorType   string `json:"monitorType"`
	ScreenHeight  int    `json:"screenHeight"`
	ScreenWidth   int    `json:"screenWidth"`
}

// USBDevice contains info about a USB device
type USBDevice struct {
	Name         string `json:"name"`
	DeviceID     string `json:"deviceId"`
	Status       string `json:"status"`
	PNPClass     string `json:"pnpClass"`
	Manufacturer string `json:"manufacturer"`
}

// Win32_DesktopMonitor WMI class
type win32DesktopMonitor struct {
	Name                                string
	MonitorType                         string
	ScreenHeight                        uint32
	ScreenWidth                         uint32
	PixelsPerXLogicalInch               uint32
}

// Win32_VideoController for display settings
type win32VideoController struct {
	CurrentHorizontalResolution uint32
	CurrentVerticalResolution   uint32
	CurrentRefreshRate          uint32
	CurrentBitsPerPixel         uint32
}

// Win32_USBHub for USB devices
type win32USBDevice struct {
	Name         string
	DeviceID     string
	Status       string
	PNPClass     string
	Manufacturer string
}

// GetInfo fetches display and peripheral information (FR-06)
func GetInfo(params interface{}) (interface{}, error) {
	if runtime.GOOS != "windows" {
		return nil, fmt.Errorf("display info only supported on Windows")
	}

	info := Info{
		HealthStatus: "Good",
	}

	// Get display information
	displays, err := getDisplays()
	if err == nil {
		info.Displays = displays
	}

	// Get USB devices
	usbDevices, err := getUSBDevices()
	if err == nil {
		info.USBDevices = usbDevices
	}

	return info, nil
}

func getDisplays() ([]DisplayInfo, error) {
	var monitors []win32DesktopMonitor
	err := wmi.Query("SELECT Name, MonitorType, ScreenHeight, ScreenWidth FROM Win32_DesktopMonitor", &monitors)
	if err != nil {
		return nil, err
	}

	var videoControllers []win32VideoController
	wmi.Query("SELECT CurrentHorizontalResolution, CurrentVerticalResolution, CurrentRefreshRate, CurrentBitsPerPixel FROM Win32_VideoController", &videoControllers)

	displays := make([]DisplayInfo, 0, len(monitors))

	for i, m := range monitors {
		display := DisplayInfo{
			Name:         m.Name,
			MonitorType:  m.MonitorType,
			ScreenHeight: int(m.ScreenHeight),
			ScreenWidth:  int(m.ScreenWidth),
			IsPrimary:    i == 0,
		}

		// Get resolution and refresh rate from video controller
		if i < len(videoControllers) {
			vc := videoControllers[i]
			display.Resolution = fmt.Sprintf("%dx%d", vc.CurrentHorizontalResolution, vc.CurrentVerticalResolution)
			display.RefreshRate = int(vc.CurrentRefreshRate)
			display.BitsPerPixel = int(vc.CurrentBitsPerPixel)
		}

		displays = append(displays, display)
	}

	return displays, nil
}

func getUSBDevices() ([]USBDevice, error) {
	var devices []win32USBDevice
	query := "SELECT Name, DeviceID, Status, PNPClass, Manufacturer FROM Win32_PnPEntity WHERE PNPClass = 'USB' OR PNPClass = 'USBDevice'"
	
	err := wmi.Query(query, &devices)
	if err != nil {
		// Try alternative query
		query = "SELECT Name, DeviceID, Status FROM Win32_USBHub"
		var hubs []struct {
			Name     string
			DeviceID string
			Status   string
		}
		err = wmi.Query(query, &hubs)
		if err != nil {
			return nil, err
		}
		
		result := make([]USBDevice, len(hubs))
		for i, h := range hubs {
			result[i] = USBDevice{
				Name:     h.Name,
				DeviceID: h.DeviceID,
				Status:   h.Status,
			}
		}
		return result, nil
	}

	result := make([]USBDevice, len(devices))
	for i, d := range devices {
		result[i] = USBDevice{
			Name:         d.Name,
			DeviceID:     d.DeviceID,
			Status:       d.Status,
			PNPClass:     d.PNPClass,
			Manufacturer: d.Manufacturer,
		}
	}

	return result, nil
}
