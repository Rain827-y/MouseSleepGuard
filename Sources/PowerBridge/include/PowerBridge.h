#pragma once
#include "Bolt.h"
#include <IOKit/IOMessage.h>
#include <IOKit/pwr_mgt/IOPMLib.h>
#include <IOKit/IOReturn.h>

// Expose the composite IOKit macros to Swift with an explicit unsigned type.
static const natural_t guardCanSleep = kIOMessageCanSystemSleep;
static const natural_t guardWillSleep = kIOMessageSystemWillSleep;
static const natural_t guardCancelled = kIOMessageSystemWillNotSleep;
static const natural_t guardPoweredOn = kIOMessageSystemHasPoweredOn;
static const IOReturn guardDenied = kIOReturnNotPermitted;
static const IOReturn guardBusy = kIOReturnExclusiveAccess;
