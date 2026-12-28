//go:build android

package storage

import _ "github.com/mattn/go-sqlite3"

// Android uses the cgo SQLite driver: modernc.org/sqlite's transpiled musl
// libc invokes legacy stat/lstat syscalls on x86_64, which Android's seccomp
// policy rejects with SIGSYS. Gomobile builds Android packages with cgo
// through the NDK, so the bundled SQLite is compiled into the Go core.
const sqliteDriverName = "sqlite3"
