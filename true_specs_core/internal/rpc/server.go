package rpc

import (
	"github.com/sheershjaiswal/true_specs_core/internal/battery"
	"github.com/sheershjaiswal/true_specs_core/internal/cpu"
	"github.com/sheershjaiswal/true_specs_core/internal/display"
	"github.com/sheershjaiswal/true_specs_core/internal/gpu"
	"github.com/sheershjaiswal/true_specs_core/internal/ram"
	"github.com/sheershjaiswal/true_specs_core/internal/security"
	"github.com/sheershjaiswal/true_specs_core/internal/storage"
)

// JSON-RPC 2.0 Error Codes
const (
	ErrParseError     = -32700
	ErrInvalidRequest = -32600
	ErrMethodNotFound = -32601
	ErrInvalidParams  = -32602
	ErrInternalError  = -32603
)

// Request represents a JSON-RPC 2.0 request
type Request struct {
	JSONRPC string      `json:"jsonrpc"`
	Method  string      `json:"method"`
	Params  interface{} `json:"params,omitempty"`
	ID      int         `json:"id"`
}

// Response represents a JSON-RPC 2.0 response
type Response struct {
	JSONRPC string      `json:"jsonrpc"`
	Result  interface{} `json:"result,omitempty"`
	Error   *RPCError   `json:"error,omitempty"`
	ID      int         `json:"id"`
}

// RPCError represents a JSON-RPC 2.0 error
type RPCError struct {
	Code    int    `json:"code"`
	Message string `json:"message"`
}

// Server handles JSON-RPC requests
type Server struct {
	handlers map[string]Handler
}

// Handler is a function that handles a specific RPC method
type Handler func(params interface{}) (interface{}, error)

// NewServer creates a new RPC server with all handlers registered
func NewServer() *Server {
	s := &Server{
		handlers: make(map[string]Handler),
	}

	// Register all hardware inspection handlers
	s.handlers["ping"] = handlePing
	s.handlers["getCPUInfo"] = cpu.GetInfo
	s.handlers["getRAMInfo"] = ram.GetInfo
	s.handlers["getStorageInfo"] = storage.GetInfo
	s.handlers["getBatteryInfo"] = battery.GetInfo
	s.handlers["getGPUInfo"] = gpu.GetInfo
	s.handlers["runGPUBenchmark"] = gpu.RunBenchmark
	s.handlers["runStorageBenchmark"] = storage.RunBenchmark
	s.handlers["getDisplayInfo"] = display.GetInfo
	s.handlers["checkSecurity"] = security.CheckAll
	s.handlers["runFullAudit"] = s.runFullAudit

	return s
}

// HandleRequest processes a JSON-RPC request and returns a response
func (s *Server) HandleRequest(req *Request) *Response {
	if req.JSONRPC != "2.0" {
		return ErrorResponse(req.ID, ErrInvalidRequest, "Invalid JSON-RPC version")
	}

	handler, exists := s.handlers[req.Method]
	if !exists {
		return ErrorResponse(req.ID, ErrMethodNotFound, "Method not found: "+req.Method)
	}

	result, err := handler(req.Params)
	if err != nil {
		return ErrorResponse(req.ID, ErrInternalError, err.Error())
	}

	return &Response{
		JSONRPC: "2.0",
		Result:  result,
		ID:      req.ID,
	}
}

// ErrorResponse creates an error response
func ErrorResponse(id int, code int, message string) *Response {
	return &Response{
		JSONRPC: "2.0",
		Error: &RPCError{
			Code:    code,
			Message: message,
		},
		ID: id,
	}
}

func handlePing(params interface{}) (interface{}, error) {
	return map[string]string{"status": "ok", "version": "1.0.0"}, nil
}

// FullAuditResult contains results from all hardware inspections
type FullAuditResult struct {
	CPU      interface{} `json:"cpu"`
	RAM      interface{} `json:"ram"`
	Storage  interface{} `json:"storage"`
	Battery  interface{} `json:"battery"`
	GPU      interface{} `json:"gpu"`
	Display  interface{} `json:"display"`
	Security interface{} `json:"security"`
}

// runFullAudit runs all hardware inspections and returns combined results
func (s *Server) runFullAudit(params interface{}) (interface{}, error) {
	result := FullAuditResult{}

	if cpuInfo, err := cpu.GetInfo(nil); err == nil {
		result.CPU = cpuInfo
	}
	if ramInfo, err := ram.GetInfo(nil); err == nil {
		result.RAM = ramInfo
	}
	if storageInfo, err := storage.GetInfo(nil); err == nil {
		result.Storage = storageInfo
	}
	if batteryInfo, err := battery.GetInfo(nil); err == nil {
		result.Battery = batteryInfo
	}
	if gpuInfo, err := gpu.GetInfo(nil); err == nil {
		result.GPU = gpuInfo
	}
	if displayInfo, err := display.GetInfo(nil); err == nil {
		result.Display = displayInfo
	}
	if securityInfo, err := security.CheckAll(nil); err == nil {
		result.Security = securityInfo
	}

	return result, nil
}
