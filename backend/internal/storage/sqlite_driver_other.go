//go:build !android

package storage

import _ "modernc.org/sqlite"

// Desktop and server builds keep the pure-Go driver so they stay cgo-free.
const sqliteDriverName = "sqlite"
