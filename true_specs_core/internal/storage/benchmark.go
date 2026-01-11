package storage

import (
	"fmt"
	"io"
	"math/rand"
	"os"
	"strings"
	"time"
)

// RunBenchmark performs Sequential and Random read/write tests (FR-15)
// Params: targetPath (string), fileSizeGB (float64/int)
func RunBenchmark(params interface{}) (interface{}, error) {
	// Parse parameters
	targetPath := ""
	fileSizeGB := 1 // Default to 1GB

	if m, ok := params.(map[string]interface{}); ok {
		if val, ok := m["targetPath"].(string); ok {
			targetPath = val
		}
		if val, ok := m["fileSizeGB"].(float64); ok {
			fileSizeGB = int(val)
		} else if val, ok := m["fileSizeGB"].(int); ok {
			fileSizeGB = val
		}
	} else if m, ok := params.(map[string]string); ok {
		if val, ok := m["targetPath"]; ok {
			targetPath = val
		}
	}

	// Clamp size (1GB to 16GB)
	if fileSizeGB < 1 {
		fileSizeGB = 1
	}
	if fileSizeGB > 16 {
		fileSizeGB = 16
	}

	dir := ""
	if targetPath != "" {
		if !strings.HasSuffix(targetPath, "\\") && !strings.HasSuffix(targetPath, "/") {
			dir = targetPath + "\\"
		} else {
			dir = targetPath
		}
	}

	// Calculate size in bytes
	fileSize := int64(fileSizeGB) * 1024 * 1024 * 1024

	// Create temp file
	file, err := os.CreateTemp(dir, "true_specs_benchmark_*.dat")
	if err != nil {
		return nil, fmt.Errorf("failed to create temp file in %s: %w", dir, err)
	}
	defer os.Remove(file.Name())
	defer file.Close()

	// 1. Sequential Write Test (Full File)
	chunkSize := 1024 * 1024 // 1MB
	data := make([]byte, chunkSize)

	startSeqWrite := time.Now()
	chunks := fileSize / int64(chunkSize)
	for i := int64(0); i < chunks; i++ {
		if _, err := file.Write(data); err != nil {
			return nil, fmt.Errorf("write failed: %w", err)
		}
	}
	file.Sync()
	seqWriteDur := time.Since(startSeqWrite)
	seqWriteMBps := float64(fileSize) / (1024 * 1024) / seqWriteDur.Seconds()

	// 2. Sequential Read Test (Full File)
	if _, err := file.Seek(0, 0); err != nil {
		return nil, fmt.Errorf("seek failed: %w", err)
	}

	startSeqRead := time.Now()
	buffer := make([]byte, chunkSize)
	for {
		_, err := file.Read(buffer)
		if err == io.EOF {
			break
		}
		if err != nil {
			return nil, err
		}
	}
	seqReadDur := time.Since(startSeqRead)
	seqReadMBps := float64(fileSize) / (1024 * 1024) / seqReadDur.Seconds()

	// 3. Random 4K Write Test (5 Seconds Duration)
	r := rand.New(rand.NewSource(time.Now().UnixNano()))
	block4k := make([]byte, 4096)
	startRndWrite := time.Now()
	rndWriteBytes := int64(0)

	// Pre-fill block with random data? Not necessary for speed, but good for realism.
	// Using zeros logic for now.

	for time.Since(startRndWrite) < 5*time.Second {
		offset := r.Int63n(fileSize - 4096)
		if _, err := file.WriteAt(block4k, offset); err != nil {
			return nil, fmt.Errorf("rnd write failed: %w", err)
		}
		rndWriteBytes += 4096
	}
	// We don't Sync() every 4K write here to measure throughput limit of OS+Disk capabilities
	// (usually tests buffered handling for small writes unless O_DIRECT).

	rndWriteDur := time.Since(startRndWrite)
	rndWriteMBps := float64(rndWriteBytes) / (1024 * 1024) / rndWriteDur.Seconds()

	// 4. Random 4K Read Test (5 Seconds Duration)
	startRndRead := time.Now()
	rndReadBytes := int64(0)

	for time.Since(startRndRead) < 5*time.Second {
		offset := r.Int63n(fileSize - 4096)
		if _, err := file.ReadAt(block4k, offset); err != nil {
			return nil, fmt.Errorf("rnd read failed: %w", err)
		}
		rndReadBytes += 4096
	}
	rndReadDur := time.Since(startRndRead)
	rndReadMBps := float64(rndReadBytes) / (1024 * 1024) / rndReadDur.Seconds()

	return map[string]interface{}{
		"readMBps":      seqReadMBps,
		"writeMBps":     seqWriteMBps,
		"randReadMBps":  rndReadMBps,
		"randWriteMBps": rndWriteMBps,
		"path":          file.Name(),
	}, nil
}
