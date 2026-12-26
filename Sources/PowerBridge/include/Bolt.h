#pragma once
#include <IOKit/IOKitLib.h>
#include <stdbool.h>

// Launch a short-lived process that owns the USB connection. Losing the
// controller closes the socket and causes the worker to restore the port.
IOReturn boltStart(const char *executable, io_service_t service, int *channel);
IOReturn boltStop(int channel);
int boltWorker(void);
IOReturn boltRemoteWake(io_service_t service, bool *enabled);
