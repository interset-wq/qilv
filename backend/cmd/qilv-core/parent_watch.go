package main

import (
	"os"
	"time"
)

// watchParent polls parentPid and asks the core to shut down once the desktop
// app that started it is gone. This prevents a stale core from holding a port
// or database handle after an abnormal app exit.
func watchParent(parentPid int, stop chan<- os.Signal) {
	ticker := time.NewTicker(2 * time.Second)
	defer ticker.Stop()
	for range ticker.C {
		if processAlive(parentPid) {
			continue
		}
		select {
		case stop <- os.Interrupt:
		default:
		}
		return
	}
}
