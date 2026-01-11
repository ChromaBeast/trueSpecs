package gpu

import (
	"fmt"
	"math"
	"runtime"
	"strings"
	"time"

	"github.com/yusufpapurcu/wmi"
)

// Info contains GPU information
type Info struct {
	GPUs         []GPUInfo `json:"gpus"`
	HealthStatus string    `json:"healthStatus"`
}

// GPUInfo contains info about a single GPU
type GPUInfo struct {
	Name               string  `json:"name"`
	Manufacturer       string  `json:"manufacturer"`
	DriverVersion      string  `json:"driverVersion"`
	DriverDate         string  `json:"driverDate"`
	VRAMGB             float64 `json:"vramGB"`
	VendorID           string  `json:"vendorId"`
	DeviceID           string  `json:"deviceId"`
	SubsystemID        string  `json:"subsystemId"`
	CurrentResolution  string  `json:"currentResolution"`
	RefreshRate        int     `json:"refreshRate"`
	IsIntegrated       bool    `json:"isIntegrated"`
	BenchmarkScore     int     `json:"benchmarkScore,omitempty"`
	ExpectedScore      int     `json:"expectedScore,omitempty"`
	VerificationStatus string  `json:"verificationStatus"`
}

// Win32_VideoController WMI class
type win32VideoController struct {
	Name                        string
	AdapterCompatibility        string
	DriverVersion               string
	DriverDate                  string
	AdapterRAM                  uint32
	PNPDeviceID                 string
	VideoModeDescription        string
	CurrentRefreshRate          uint32
	CurrentHorizontalResolution uint32
	CurrentVerticalResolution   uint32
}

// MSAcpi_Thermal_ZoneTemperature - alternative VRAM query
type win32DisplayConfiguration struct {
	DeviceName string
	BitsPerPel uint32
	PelsWidth  uint32
	PelsHeight uint32
}

// GPU baseline database for verification
var gpuBaselines = map[string]GPUBaseline{
	// --- NVIDIA RTX 50 Series (Desktop) ---
	// Huge leap due to 512-bit bus + GDDR7
	"NVIDIA GeForce RTX 5090":    {MinScore: 45000, VRAMMin: 32, VRAMMax: 32, ComputeUnits: 21760},
	"NVIDIA GeForce RTX 5080":    {MinScore: 28000, VRAMMin: 16, VRAMMax: 16, ComputeUnits: 10752},
	"NVIDIA GeForce RTX 5070 Ti": {MinScore: 22000, VRAMMin: 16, VRAMMax: 16, ComputeUnits: 8960},
	"NVIDIA GeForce RTX 5070":    {MinScore: 18000, VRAMMin: 12, VRAMMax: 12, ComputeUnits: 6144},
	// 5060 Ti likely to have 8GB and 16GB variants like the 40-series
	"NVIDIA GeForce RTX 5060 Ti": {MinScore: 13500, VRAMMin: 8, VRAMMax: 16, ComputeUnits: 4608},
	"NVIDIA GeForce RTX 5060":    {MinScore: 10500, VRAMMin: 8, VRAMMax: 8, ComputeUnits: 3840},

	// --- NVIDIA RTX 50 Series (Laptop) ---
	// Note: 5090 Laptop drops to 24GB (unlike Desktop 32GB)
	"NVIDIA GeForce RTX 5090 Laptop GPU":    {MinScore: 25000, VRAMMin: 24, VRAMMax: 24, ComputeUnits: 10496},
	"NVIDIA GeForce RTX 5080 Laptop GPU":    {MinScore: 19000, VRAMMin: 16, VRAMMax: 16, ComputeUnits: 7680},
	"NVIDIA GeForce RTX 5070 Ti Laptop GPU": {MinScore: 15000, VRAMMin: 12, VRAMMax: 12, ComputeUnits: 5888},
	"NVIDIA GeForce RTX 5070 Laptop GPU":    {MinScore: 12500, VRAMMin: 8, VRAMMax: 8, ComputeUnits: 4608},
	"NVIDIA GeForce RTX 5060 Laptop GPU":    {MinScore: 9000, VRAMMin: 8, VRAMMax: 8, ComputeUnits: 3328},
	"NVIDIA GeForce RTX 5050 Laptop GPU":    {MinScore: 6500, VRAMMin: 8, VRAMMax: 8, ComputeUnits: 2560},
	// --- NVIDIA RTX 40 Series (Desktop) ---
	"NVIDIA GeForce RTX 4090":    {MinScore: 32000, VRAMMin: 24, VRAMMax: 24, ComputeUnits: 16384},
	"NVIDIA GeForce RTX 4080":    {MinScore: 22000, VRAMMin: 16, VRAMMax: 16, ComputeUnits: 9728},
	"NVIDIA GeForce RTX 4070 Ti": {MinScore: 18000, VRAMMin: 12, VRAMMax: 12, ComputeUnits: 7680},
	"NVIDIA GeForce RTX 4070":    {MinScore: 15000, VRAMMin: 12, VRAMMax: 12, ComputeUnits: 5888},
	"NVIDIA GeForce RTX 4060 Ti": {MinScore: 11000, VRAMMin: 8, VRAMMax: 16, ComputeUnits: 4352}, // 8GB and 16GB variants
	"NVIDIA GeForce RTX 4060":    {MinScore: 9000, VRAMMin: 8, VRAMMax: 8, ComputeUnits: 3072},

	// --- NVIDIA RTX 40 Series (Laptop) ---
	"NVIDIA GeForce RTX 4090 Laptop GPU": {MinScore: 20000, VRAMMin: 16, VRAMMax: 16, ComputeUnits: 9728},
	"NVIDIA GeForce RTX 4080 Laptop GPU": {MinScore: 16000, VRAMMin: 12, VRAMMax: 12, ComputeUnits: 7424},
	"NVIDIA GeForce RTX 4070 Laptop GPU": {MinScore: 11000, VRAMMin: 8, VRAMMax: 8, ComputeUnits: 4608},
	"NVIDIA GeForce RTX 4060 Laptop GPU": {MinScore: 8500, VRAMMin: 8, VRAMMax: 8, ComputeUnits: 3072},
	"NVIDIA GeForce RTX 4050 Laptop GPU": {MinScore: 6000, VRAMMin: 6, VRAMMax: 6, ComputeUnits: 2560},

	// --- NVIDIA RTX 30 Series (Desktop) ---
	"NVIDIA GeForce RTX 3090 Ti": {MinScore: 21000, VRAMMin: 24, VRAMMax: 24, ComputeUnits: 10752},
	"NVIDIA GeForce RTX 3090":    {MinScore: 19500, VRAMMin: 24, VRAMMax: 24, ComputeUnits: 10496},
	"NVIDIA GeForce RTX 3080 Ti": {MinScore: 18000, VRAMMin: 12, VRAMMax: 12, ComputeUnits: 10240},
	"NVIDIA GeForce RTX 3080":    {MinScore: 16000, VRAMMin: 10, VRAMMax: 12, ComputeUnits: 8704}, // 10GB and 12GB variants
	"NVIDIA GeForce RTX 3070 Ti": {MinScore: 14000, VRAMMin: 8, VRAMMax: 8, ComputeUnits: 6144},
	"NVIDIA GeForce RTX 3070":    {MinScore: 12500, VRAMMin: 8, VRAMMax: 8, ComputeUnits: 5888},
	"NVIDIA GeForce RTX 3060 Ti": {MinScore: 11000, VRAMMin: 8, VRAMMax: 8, ComputeUnits: 4864},
	"NVIDIA GeForce RTX 3060":    {MinScore: 8000, VRAMMin: 8, VRAMMax: 12, ComputeUnits: 3584}, // 8GB and 12GB variants
	"NVIDIA GeForce RTX 3050":    {MinScore: 5000, VRAMMin: 6, VRAMMax: 8, ComputeUnits: 2304},  // 6GB (2304 cores) and 8GB (2560 cores)

	// --- NVIDIA RTX 30 Series (Laptop) ---
	"NVIDIA GeForce RTX 3080 Laptop GPU":    {MinScore: 12000, VRAMMin: 8, VRAMMax: 16, ComputeUnits: 6144}, // 8GB and 16GB variants
	"NVIDIA GeForce RTX 3070 Laptop GPU":    {MinScore: 10000, VRAMMin: 8, VRAMMax: 8, ComputeUnits: 5120},
	"NVIDIA GeForce RTX 3060 Laptop GPU":    {MinScore: 7500, VRAMMin: 6, VRAMMax: 6, ComputeUnits: 3840},
	"NVIDIA GeForce RTX 3050 Ti Laptop GPU": {MinScore: 5500, VRAMMin: 4, VRAMMax: 4, ComputeUnits: 2560},
	"NVIDIA GeForce RTX 3050 Laptop GPU":    {MinScore: 4800, VRAMMin: 4, VRAMMax: 6, ComputeUnits: 2048}, // 4GB and 6GB variants exist

	// --- NVIDIA GTX 16 Series ---
	"NVIDIA GeForce GTX 1660 Ti":    {MinScore: 5800, VRAMMin: 6, VRAMMax: 6, ComputeUnits: 1536},
	"NVIDIA GeForce GTX 1660 SUPER": {MinScore: 5600, VRAMMin: 6, VRAMMax: 6, ComputeUnits: 1408},
	"NVIDIA GeForce GTX 1660":       {MinScore: 5000, VRAMMin: 6, VRAMMax: 6, ComputeUnits: 1408},
	"NVIDIA GeForce GTX 1650 SUPER": {MinScore: 4500, VRAMMin: 4, VRAMMax: 4, ComputeUnits: 1280},
	"NVIDIA GeForce GTX 1650":       {MinScore: 3200, VRAMMin: 4, VRAMMax: 4, ComputeUnits: 896},
	"NVIDIA GeForce GTX 1050 Ti":    {MinScore: 2300, VRAMMin: 4, VRAMMax: 4, ComputeUnits: 768},

	// --- AMD Radeon RX 7000 Series (Using Stream Processors for ComputeUnits) ---
	"AMD Radeon RX 7900 XTX": {MinScore: 24000, VRAMMin: 24, VRAMMax: 24, ComputeUnits: 6144},
	"AMD Radeon RX 7900 XT":  {MinScore: 20000, VRAMMin: 20, VRAMMax: 20, ComputeUnits: 5376},
	"AMD Radeon RX 7800 XT":  {MinScore: 15000, VRAMMin: 16, VRAMMax: 16, ComputeUnits: 3840},
	"AMD Radeon RX 7700 XT":  {MinScore: 13000, VRAMMin: 12, VRAMMax: 12, ComputeUnits: 3456},
	"AMD Radeon RX 7600":     {MinScore: 8000, VRAMMin: 8, VRAMMax: 8, ComputeUnits: 2048},

	// --- AMD Radeon RX 6000 Series ---
	"AMD Radeon RX 6950 XT": {MinScore: 17000, VRAMMin: 16, VRAMMax: 16, ComputeUnits: 5120},
	"AMD Radeon RX 6800 XT": {MinScore: 15500, VRAMMin: 16, VRAMMax: 16, ComputeUnits: 4608},
	"AMD Radeon RX 6800":    {MinScore: 13000, VRAMMin: 16, VRAMMax: 16, ComputeUnits: 3840},
	"AMD Radeon RX 6700 XT": {MinScore: 10000, VRAMMin: 12, VRAMMax: 12, ComputeUnits: 2560},
	"AMD Radeon RX 6600 XT": {MinScore: 8000, VRAMMin: 8, VRAMMax: 8, ComputeUnits: 2048},
	"AMD Radeon RX 6600":    {MinScore: 6500, VRAMMin: 8, VRAMMax: 8, ComputeUnits: 1792},

	// --- Intel Integrated (Using Execution Units 'EUs' for ComputeUnits) ---
	// Note: Intel scores are much lower. EUs are not comparable to CUDA cores.
	"Intel UHD Graphics 770": {MinScore: 800, VRAMMin: 0, VRAMMax: 64, ComputeUnits: 32}, // Shared memory (VRAM is dynamic)
	"Intel UHD Graphics 730": {MinScore: 500, VRAMMin: 0, VRAMMax: 64, ComputeUnits: 24},
	"Intel Iris Xe Graphics": {MinScore: 1200, VRAMMin: 0, VRAMMax: 64, ComputeUnits: 80}, // Iris Xe ranges 80-96 EUs usually
}

// GPUBaseline contains expected specs for verification
type GPUBaseline struct {
	MinScore     int
	VRAMMin      float64
	VRAMMax      float64
	ComputeUnits int
}

// GetInfo fetches GPU information via WMI (FR-05 Layer 1)
func GetInfo(params interface{}) (interface{}, error) {
	if runtime.GOOS != "windows" {
		return nil, fmt.Errorf("GPU info only supported on Windows")
	}

	var controllers []win32VideoController
	query := "SELECT Name, AdapterCompatibility, DriverVersion, DriverDate, AdapterRAM, PNPDeviceID, VideoModeDescription, CurrentRefreshRate, CurrentHorizontalResolution, CurrentVerticalResolution FROM Win32_VideoController"

	err := wmi.Query(query, &controllers)
	if err != nil {
		return nil, fmt.Errorf("WMI query failed: %w", err)
	}

	gpus := make([]GPUInfo, 0, len(controllers))
	overallHealth := "Good"

	for _, c := range controllers {
		gpu := GPUInfo{
			Name:          c.Name,
			Manufacturer:  c.AdapterCompatibility,
			DriverVersion: c.DriverVersion,
			DriverDate:    c.DriverDate,
			RefreshRate:   int(c.CurrentRefreshRate),
			IsIntegrated:  isIntegratedGPU(c.Name),
		}

		// Calculate VRAM - AdapterRAM is uint32 which overflows at 4GB
		// For dedicated GPUs, try to get accurate VRAM from registry or estimate from GPU name
		gpu.VRAMGB = calculateVRAM(c.Name, c.AdapterRAM, gpu.IsIntegrated)

		// Parse PNP Device ID for vendor/device IDs
		gpu.VendorID, gpu.DeviceID, gpu.SubsystemID = parsePNPDeviceID(c.PNPDeviceID)

		// Set resolution
		if c.CurrentHorizontalResolution > 0 && c.CurrentVerticalResolution > 0 {
			gpu.CurrentResolution = fmt.Sprintf("%dx%d", c.CurrentHorizontalResolution, c.CurrentVerticalResolution)
		}

		// Layer 1 verification: Check VRAM against baseline
		gpu.VerificationStatus = verifyGPU(gpu)
		if gpu.VerificationStatus == "SUSPICIOUS" || gpu.VerificationStatus == "FAKE" {
			overallHealth = "Warning"
		}

		gpus = append(gpus, gpu)
	}

	return Info{
		GPUs:         gpus,
		HealthStatus: overallHealth,
	}, nil
}

// calculateVRAM calculates the correct VRAM, handling uint32 overflow
// WMI AdapterRAM is uint32 which overflows at ~4GB
// For GPUs with >4GB VRAM, we need alternative methods
func calculateVRAM(gpuName string, adapterRAM uint32, isIntegrated bool) float64 {
	// For integrated GPUs, use shared memory (typically 0 or small)
	if isIntegrated {
		if adapterRAM > 0 {
			vramBytes := uint64(adapterRAM)
			return float64(vramBytes) / (1024 * 1024 * 1024)
		}
		return 0
	}

	// FIRST: Check GPU name for VRAM hints - this is most reliable
	// Many GPU names include VRAM size which is accurate
	if strings.Contains(gpuName, "24GB") || strings.Contains(gpuName, "24 GB") {
		return 24
	} else if strings.Contains(gpuName, "16GB") || strings.Contains(gpuName, "16 GB") {
		return 16
	} else if strings.Contains(gpuName, "12GB") || strings.Contains(gpuName, "12 GB") {
		return 12
	} else if strings.Contains(gpuName, "8GB") || strings.Contains(gpuName, "8 GB") {
		return 8
	} else if strings.Contains(gpuName, "6GB") || strings.Contains(gpuName, "6 GB") {
		return 6
	} else if strings.Contains(gpuName, "4GB") || strings.Contains(gpuName, "4 GB") {
		return 4
	}

	// Check for specific known laptop GPU models
	// RTX 3050 Laptop GPU = 6GB (most common variant)
	if strings.Contains(gpuName, "RTX 3050") && strings.Contains(gpuName, "Laptop") {
		return 6
	}
	// RTX 3060 Laptop GPU = 6GB
	if strings.Contains(gpuName, "RTX 3060") && strings.Contains(gpuName, "Laptop") {
		return 6
	}

	// Check baseline database for known GPUs
	for name, baseline := range gpuBaselines {
		if strings.Contains(gpuName, strings.TrimPrefix(name, "NVIDIA ")) ||
			strings.Contains(gpuName, strings.TrimPrefix(name, "AMD ")) ||
			strings.Contains(gpuName, name) {
			// If VRAMMin == VRAMMax, it's exact
			if baseline.VRAMMin == baseline.VRAMMax {
				return baseline.VRAMMin
			}
			return baseline.VRAMMax
		}
	}

	// LAST RESORT: Try WMI value (only for unknown GPUs)
	// Note: This is unreliable for GPUs >4GB due to uint32 overflow
	vramBytes := uint64(adapterRAM)
	vramGB := float64(vramBytes) / (1024 * 1024 * 1024)

	if vramGB >= 1 && vramGB <= 4 {
		return math.Round(vramGB*2) / 2
	}

	// Complete fallback
	return 4
}

// RunBenchmark runs GPU stress test (FR-05 Layer 3)
func RunBenchmark(params interface{}) (interface{}, error) {
	if runtime.GOOS != "windows" {
		return nil, fmt.Errorf("GPU benchmark only supported on Windows")
	}

	// Get GPU info first
	infoResult, err := GetInfo(nil)
	if err != nil {
		return nil, err
	}
	info := infoResult.(Info)

	results := make([]map[string]interface{}, 0)

	for _, gpu := range info.GPUs {
		if gpu.IsIntegrated {
			results = append(results, map[string]interface{}{
				"name":    gpu.Name,
				"skipped": true,
				"reason":  "Integrated GPU - benchmark skipped",
			})
			continue
		}

		// Run compute benchmark
		score := runMatrixBenchmark()
		expectedScore := getExpectedScore(gpu.Name)
		verification := "VERIFIED"

		if expectedScore > 0 {
			if score < int(float64(expectedScore)*0.7) {
				verification = "SUSPICIOUS"
			} else if score < int(float64(expectedScore)*0.5) {
				verification = "FAKE"
			}
		}

		results = append(results, map[string]interface{}{
			"name":              gpu.Name,
			"score":             score,
			"expectedScore":     expectedScore,
			"verification":      verification,
			"percentOfExpected": float64(score) / float64(expectedScore) * 100,
		})
	}

	return map[string]interface{}{
		"results":  results,
		"duration": "10s",
		"testType": "Matrix Multiplication (FP32)",
	}, nil
}

// runMatrixBenchmark runs a CPU-based benchmark as fallback
// Real implementation would use DirectX/OpenCL compute shaders
func runMatrixBenchmark() int {
	start := time.Now()
	iterations := 0
	matrixSize := 256

	// Run for ~10 seconds
	for time.Since(start) < 10*time.Second {
		// Simple matrix multiplication (CPU fallback)
		a := make([][]float32, matrixSize)
		b := make([][]float32, matrixSize)
		c := make([][]float32, matrixSize)

		for i := 0; i < matrixSize; i++ {
			a[i] = make([]float32, matrixSize)
			b[i] = make([]float32, matrixSize)
			c[i] = make([]float32, matrixSize)
			for j := 0; j < matrixSize; j++ {
				a[i][j] = float32(i + j)
				b[i][j] = float32(i - j)
			}
		}

		for i := 0; i < matrixSize; i++ {
			for j := 0; j < matrixSize; j++ {
				for k := 0; k < matrixSize; k++ {
					c[i][j] += a[i][k] * b[k][j]
				}
			}
		}
		iterations++
	}

	// Score based on iterations completed
	// This is placeholder - real GPU benchmark would be much faster
	return iterations * 100
}

func verifyGPU(gpu GPUInfo) string {
	// Find matching baseline
	for name, baseline := range gpuBaselines {
		if strings.Contains(gpu.Name, strings.TrimPrefix(name, "NVIDIA ")) ||
			strings.Contains(gpu.Name, strings.TrimPrefix(name, "AMD ")) ||
			strings.Contains(gpu.Name, name) {
			// Check VRAM
			if gpu.VRAMGB > 0 {
				if gpu.VRAMGB < baseline.VRAMMin*0.8 {
					return "SUSPICIOUS"
				}
			}
			gpu.ExpectedScore = baseline.MinScore
			return "PENDING_BENCHMARK"
		}
	}
	return "UNKNOWN_GPU"
}

func getExpectedScore(gpuName string) int {
	for name, baseline := range gpuBaselines {
		if strings.Contains(gpuName, strings.TrimPrefix(name, "NVIDIA ")) ||
			strings.Contains(gpuName, strings.TrimPrefix(name, "AMD ")) ||
			strings.Contains(gpuName, name) {
			return baseline.MinScore
		}
	}
	return 0
}

func isIntegratedGPU(name string) bool {
	integratedKeywords := []string{
		"Intel", "UHD", "Iris", "HD Graphics",
		"Vega", "APU", "Integrated",
	}
	for _, kw := range integratedKeywords {
		if strings.Contains(name, kw) {
			return true
		}
	}
	return false
}

func parsePNPDeviceID(pnpID string) (vendor, device, subsys string) {
	// Example: PCI\VEN_10DE&DEV_2504&SUBSYS_88AC1043&REV_A1\...
	parts := strings.Split(pnpID, "&")
	for _, p := range parts {
		if strings.HasPrefix(p, "VEN_") {
			vendor = strings.TrimPrefix(p, "VEN_")
		} else if strings.HasPrefix(p, "DEV_") {
			device = strings.TrimPrefix(p, "DEV_")
		} else if strings.HasPrefix(p, "SUBSYS_") {
			subsys = strings.TrimPrefix(p, "SUBSYS_")
		}
	}
	return
}
