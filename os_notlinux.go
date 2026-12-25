//go:build !linux

package main

import (
	"os/exec"
)

func osSetSysProcAttr(*exec.Cmd) {}
