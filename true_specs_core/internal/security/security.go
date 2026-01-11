package security

import (
	"crypto/ed25519"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"os"
	"runtime"
	"strings"

	"github.com/yusufpapurcu/wmi"
)

// CheckResult contains security check results
type CheckResult struct {
	IsVM             bool     `json:"isVm"`
	VMIndicators     []string `json:"vmIndicators,omitempty"`
	VMType           string   `json:"vmType,omitempty"`
	SecurityStatus   string   `json:"securityStatus"`
	SystemIntegrity  string   `json:"systemIntegrity"`
}

// Win32_ComputerSystem for VM detection
type win32ComputerSystem struct {
	Manufacturer string
	Model        string
}

// Win32_BIOS for VM detection
type win32BIOS struct {
	Manufacturer  string
	SerialNumber  string
	Version       string
}

// Win32_BaseBoard for VM detection
type win32BaseBoard struct {
	Manufacturer string
	Product      string
}

// CheckAll runs all security checks (SR-01)
func CheckAll(params interface{}) (interface{}, error) {
	if runtime.GOOS != "windows" {
		return nil, fmt.Errorf("security checks only supported on Windows")
	}

	result := CheckResult{
		SecurityStatus:  "Good",
		SystemIntegrity: "OK",
	}

	// SR-01: VM Detection
	result.IsVM, result.VMIndicators, result.VMType = detectVM()
	
	if result.IsVM {
		result.SecurityStatus = "Warning"
	}

	return result, nil
}

// detectVM checks for virtual machine indicators
func detectVM() (bool, []string, string) {
	indicators := make([]string, 0)
	vmType := ""

	// Check 1: Computer System manufacturer/model
	var systems []win32ComputerSystem
	err := wmi.Query("SELECT Manufacturer, Model FROM Win32_ComputerSystem", &systems)
	if err == nil && len(systems) > 0 {
		sys := systems[0]
		mfg := strings.ToLower(sys.Manufacturer)
		model := strings.ToLower(sys.Model)

		vmPatterns := map[string]string{
			"vmware":       "VMware",
			"virtual":      "VirtualBox/Hyper-V",
			"virtualbox":   "VirtualBox",
			"innotek":      "VirtualBox",
			"qemu":         "QEMU",
			"kvm":          "KVM",
			"xen":          "Xen",
			"parallels":    "Parallels",
			"microsoft":    "Hyper-V",
			"hyper-v":      "Hyper-V",
		}

		for pattern, vm := range vmPatterns {
			if strings.Contains(mfg, pattern) || strings.Contains(model, pattern) {
				indicators = append(indicators, fmt.Sprintf("System manufacturer: %s, Model: %s", sys.Manufacturer, sys.Model))
				vmType = vm
			}
		}
	}

	// Check 2: BIOS information
	var bios []win32BIOS
	err = wmi.Query("SELECT Manufacturer, SerialNumber, Version FROM Win32_BIOS", &bios)
	if err == nil && len(bios) > 0 {
		b := bios[0]
		biosMfg := strings.ToLower(b.Manufacturer)
		biosVer := strings.ToLower(b.Version)
		biosSerial := strings.ToLower(b.SerialNumber)

		vmBiosPatterns := []string{"vmware", "virtual", "vbox", "qemu", "xen", "bochs", "seabios"}
		for _, pattern := range vmBiosPatterns {
			if strings.Contains(biosMfg, pattern) || strings.Contains(biosVer, pattern) || strings.Contains(biosSerial, pattern) {
				indicators = append(indicators, fmt.Sprintf("BIOS: %s - %s", b.Manufacturer, b.Version))
			}
		}
	}

	// Check 3: Baseboard/Motherboard
	var baseboards []win32BaseBoard
	err = wmi.Query("SELECT Manufacturer, Product FROM Win32_BaseBoard", &baseboards)
	if err == nil && len(baseboards) > 0 {
		bb := baseboards[0]
		bbMfg := strings.ToLower(bb.Manufacturer)
		bbProduct := strings.ToLower(bb.Product)

		vmBBPatterns := []string{"vmware", "virtual", "qemu", "xen"}
		for _, pattern := range vmBBPatterns {
			if strings.Contains(bbMfg, pattern) || strings.Contains(bbProduct, pattern) {
				indicators = append(indicators, fmt.Sprintf("Baseboard: %s - %s", bb.Manufacturer, bb.Product))
			}
		}
	}

	// Check 4: Environment variables
	vmEnvVars := []string{
		"VMWARE_IP_ADDR",
		"VBOX_MSI_INSTALL_PATH",
	}
	for _, envVar := range vmEnvVars {
		if os.Getenv(envVar) != "" {
			indicators = append(indicators, fmt.Sprintf("Environment variable: %s", envVar))
		}
	}

	// Check 5: Known VM MAC address prefixes (first 3 bytes)
	// VMware: 00:0C:29, 00:50:56
	// VirtualBox: 08:00:27
	// Hyper-V: 00:15:5D
	// This would require network interface enumeration - simplified for MVP

	isVM := len(indicators) > 0
	return isVM, indicators, vmType
}

// SignPayload signs data with ED25519 for API security (SR-02)
func SignPayload(data interface{}, privateKey ed25519.PrivateKey) (string, string, error) {
	// Marshal data to JSON
	jsonData, err := json.Marshal(data)
	if err != nil {
		return "", "", fmt.Errorf("failed to marshal data: %w", err)
	}

	// Create SHA-256 hash of the data
	hash := sha256.Sum256(jsonData)
	hashHex := hex.EncodeToString(hash[:])

	// Sign the hash
	signature := ed25519.Sign(privateKey, hash[:])
	signatureHex := hex.EncodeToString(signature)

	return hashHex, signatureHex, nil
}

// VerifySignature verifies an ED25519 signature
func VerifySignature(data interface{}, signatureHex string, publicKey ed25519.PublicKey) (bool, error) {
	jsonData, err := json.Marshal(data)
	if err != nil {
		return false, fmt.Errorf("failed to marshal data: %w", err)
	}

	hash := sha256.Sum256(jsonData)

	signature, err := hex.DecodeString(signatureHex)
	if err != nil {
		return false, fmt.Errorf("failed to decode signature: %w", err)
	}

	return ed25519.Verify(publicKey, hash[:], signature), nil
}

// GenerateReportHash creates a SHA-256 hash of report data (for certificate)
func GenerateReportHash(data interface{}) (string, error) {
	jsonData, err := json.Marshal(data)
	if err != nil {
		return "", fmt.Errorf("failed to marshal data: %w", err)
	}

	hash := sha256.Sum256(jsonData)
	return hex.EncodeToString(hash[:8]), nil // Short hash for URLs
}
