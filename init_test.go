package main

import (
	"math/rand/v2"
	"net"
	"os"
	"runtime"
	"strconv"
	"sync/atomic"
	"testing"
	"time"

	"github.com/powerman/check"
	"github.com/powerman/fileuri"
)

var (
	testTimeFactor = floatGetenv("GO_TEST_TIME_FACTOR", 1.0)
	testSecond     = time.Duration(testTimeFactor) * time.Second

	isWindows = runtime.GOOS == "windows"
	shellCmd  = func() []string {
		if isWindows {
			return []string{"powershell", "-NoProfile", "-Command", "Start-Sleep -Seconds 1; exit 42"}
		}
		return []string{"sh", "-c", "sleep 1; exit 42"}
	}()
)

func floatGetenv(name string, def float64) float64 {
	v, err := strconv.ParseFloat(os.Getenv(name), 64)
	if err == nil {
		return v
	}
	return def
}

type checkC struct{ *check.C }

func checkT(t *testing.T) *checkC               { t.Helper(); return &checkC{C: check.T(t)} }
func (c *checkC) NoErr(_ any, err error)        { c.Helper(); c.Must(c.Nil(err)) }
func (c *checkC) NoErrInt(v int, err error) int { c.Helper(); c.Must(c.Nil(err)); return v }

func (c *checkC) NoErrBuf(v []byte, err error) []byte { c.Helper(); c.Must(c.Nil(err)); return v }

func (c *checkC) NoErrFile(v *os.File, err error) *os.File { c.Helper(); c.Must(c.Nil(err)); return v }

func (c *checkC) NoErrListen(v net.Listener, err error) net.Listener {
	c.Helper()
	c.Must(c.Nil(err))
	return v
}

// The port is free between its choice and its use, so something else can still take it. By default,
// systems give connections ports from 32768 or higher, which makes that unlikely for these. The
// random start makes it unlikely that two test runs at the same time choose the same one.
const (
	firstTestPort = 20000
	testPorts     = 10000
)

var lastTestPort atomic.Uint32

// UnusedAddr returns a local TCP address where nothing listens, a different one for each call.
func (c *checkC) UnusedAddr() string {
	c.Helper()
	for range testPorts {
		port := firstTestPort + int(lastTestPort.Add(1)%testPorts)
		addr := net.JoinHostPort("127.0.0.1", strconv.Itoa(port))
		ln, err := (&net.ListenConfig{}).Listen(c.Context(), "tcp", addr)
		if err == nil {
			c.Must(c.Nil(ln.Close()))
			return addr
		}
	}
	c.Fatal("no unused port")
	return ""
}

func (c *checkC) FileURI(path string) string {
	c.Helper()
	u, err := fileuri.FromFilePath(path)
	c.Must(c.Nil(err))
	return u.String()
}

func (c *checkC) TempPath() string {
	c.Helper()
	f := c.NoErrFile(os.CreateTemp("", "gotest"))
	c.Nil(f.Close())
	c.Nil(os.Remove(f.Name()))
	return f.Name()
}

func TestMain(m *testing.M) {
	lastTestPort.Store(rand.Uint32N(testPorts))
	if os.Getenv("GO_WANT_HELPER_PROCESS") == "" { // don't do this again in subprocess
		// Vars for use in testdata/ templates.
		os.Setenv("A", "10")
		os.Setenv("B", "20")
		os.Unsetenv("C")
	}

	check.TestMain(m)
}
