package main

import (
	"bufio"
	"encoding/json"
	"fmt"
	"os"

	"github.com/sheershjaiswal/true_specs_core/internal/rpc"
)

func main() {
	fmt.Fprintln(os.Stderr, "True-Specs Hardware Inspector v1.0.0")
	fmt.Fprintln(os.Stderr, "Ready for JSON-RPC commands...")

	server := rpc.NewServer()

	scanner := bufio.NewScanner(os.Stdin)
	for scanner.Scan() {
		line := scanner.Text()
		if line == "" {
			continue
		}

		var request rpc.Request
		if err := json.Unmarshal([]byte(line), &request); err != nil {
			response := rpc.ErrorResponse(0, rpc.ErrParseError, "Invalid JSON")
			sendResponse(response)
			continue
		}

		response := server.HandleRequest(&request)
		sendResponse(response)
	}

	if err := scanner.Err(); err != nil {
		fmt.Fprintf(os.Stderr, "Error reading stdin: %v\n", err)
		os.Exit(1)
	}
}

func sendResponse(response *rpc.Response) {
	data, err := json.Marshal(response)
	if err != nil {
		fmt.Fprintf(os.Stderr, "Error marshaling response: %v\n", err)
		return
	}
	fmt.Println(string(data))
}
