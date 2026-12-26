#include "Bolt.h"
#include <fcntl.h>
#include <sys/wait.h>
#include <dispatch/dispatch.h>
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOCFPlugIn.h>
#include <IOKit/usb/IOUSBLib.h>
#include <errno.h>
#include <poll.h>
#include <spawn.h>
#include <sys/socket.h>
#include <unistd.h>

typedef IOUSBDeviceInterface182 **USB;

static IOReturn connectBolt(io_service_t service, USB *out) {
    IOCFPlugInInterface **plugin = NULL;
    SInt32 score = 0;
    IOReturn result = IOCreatePlugInInterfaceForService(service, kIOUSBDeviceUserClientTypeID,
                                                      kIOCFPlugInInterfaceID, &plugin, &score);
    if (result != kIOReturnSuccess) return result;
    USB usb = NULL;
    HRESULT query = (*plugin)->QueryInterface(plugin, CFUUIDGetUUIDBytes(kIOUSBDeviceInterfaceID182),
                                             (LPVOID *)&usb);
    (*plugin)->Release(plugin);
    if (query || !usb) return kIOReturnUnsupported;

    UInt16 vendor = 0, product = 0;
    (*usb)->GetDeviceVendor(usb, &vendor);
    (*usb)->GetDeviceProduct(usb, &product);
    if (vendor != 0x046d || product != 0xc548) {
        (*usb)->Release(usb);
        return kIOReturnBadArgument;
    }
    // Never seize a busy USB device or detach any system driver.
    result = (*usb)->USBDeviceOpen(usb);
    if (result != kIOReturnSuccess) {
        (*usb)->Release(usb);
        return result;
    }
    *out = usb;
    return kIOReturnSuccess;
}

static void disconnect(USB usb) {
    (*usb)->USBDeviceClose(usb);
    (*usb)->Release(usb);
}

static IOReturn getWake(USB usb, bool *enabled) {
    UInt16 flags = 0;
    IOUSBDevRequestTO request = {
        .bmRequestType = 0x80, .bRequest = kUSBRqGetStatus,
        .wLength = sizeof(flags), .pData = &flags,
        .noDataTimeout = 350, .completionTimeout = 600
    };
    IOReturn result = (*usb)->DeviceRequestTO(usb, &request);
    if (result != kIOReturnSuccess) return result;
    if (request.wLenDone != sizeof(flags)) return kIOReturnUnderrun;
    *enabled = (CFSwapInt16LittleToHost(flags) & 2) != 0;
    return kIOReturnSuccess;
}

// USB configuration 0 is the standard temporary unconfigured state.
// No firmware, pairing memory, or hub configuration is written.
static IOReturn changeConfiguration(USB usb, UInt8 value) {
    IOReturn result = (*usb)->SetConfiguration(usb, value);
    if (result != kIOReturnSuccess) return result;
    UInt8 actual = 255;
    result = (*usb)->GetConfiguration(usb, &actual);
    if (result != kIOReturnSuccess) return result;
    return actual == value ? kIOReturnSuccess : kIOReturnIOError;
}

IOReturn boltRemoteWake(io_service_t service, bool *enabled) {
    USB usb = NULL;
    IOReturn result = connectBolt(service, &usb);
    if (result) return result;
    result = getWake(usb, enabled);
    disconnect(usb);
    return result;
}

// Use a private socket pair, never a listening port. Launch into the same
// user account without additional privileges. The child only accepts an ID
// with the hard-coded Bolt VID/PID and a single release command.
static bool writeAll(int fd, const void *bytes, size_t count) {
    while (count) {
        ssize_t n = write(fd, bytes, count);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) return false;
        bytes = (const char *)bytes + n;
        count -= n;
    }
    return true;
}

static bool readAll(int fd, void *bytes, size_t count, int timeout) {
    while (count) {
        struct pollfd p = { .fd = fd, .events = POLLIN };
        int ready = poll(&p, 1, timeout);
        if (ready < 0 && errno == EINTR) continue;
        if (ready < 1) return false;
        ssize_t n = read(fd, bytes, count);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) return false;
        bytes = (char *)bytes + n;
        count -= n;
    }
    return true;
}

int boltWorker(void) {
    const int fd = STDIN_FILENO;
    uint64_t registryID = 0;
    if (!readAll(fd, &registryID, sizeof(registryID), 3000)) return 2;
    io_service_t service = IOServiceGetMatchingService(kIOMainPortDefault, IORegistryEntryIDMatching(registryID));
    IOReturn result = kIOReturnNoDevice;
    USB usb = NULL;
    if (service) {
        result = connectBolt(service, &usb);
        IOObjectRelease(service);
    }
    UInt8 original = 0;
    if (!result) result = (*usb)->GetConfiguration(usb, &original);
    if (!result && original != 1) result = kIOReturnNotReady;
    bool attempted = result == kIOReturnSuccess;
    if (attempted) result = changeConfiguration(usb, 0);
    if (writeAll(fd, &result, sizeof(result)) && !result) {
        char command;
        // EOF (including parent crash) is equivalent to a normal release.
        readAll(fd, &command, 1, -1);
    }
    if (!usb) return 1;
    IOReturn restored = kIOReturnSuccess;
    if (attempted) {
        for (int retry = 0; retry < 3; retry++) {
            if (retry) usleep(200000);
            UInt8 current = 0;
            if ((*usb)->GetConfiguration(usb, &current) == kIOReturnSuccess && current == original) {
                restored = kIOReturnSuccess;
                break;
            }
            restored = changeConfiguration(usb, original);
            if (!restored) break;
        }
    }
    disconnect(usb);
    if (!result) writeAll(fd, &restored, sizeof(restored));
    return result || restored ? 1 : 0;
}

static void reap(void *context) {
    pid_t pid = (pid_t)(intptr_t)context;
    while (waitpid(pid, NULL, 0) < 0 && errno == EINTR) {}
}

IOReturn boltStart(const char *executable, io_service_t service, int *channel) {
    uint64_t id = 0;
    if (IORegistryEntryGetRegistryEntryID(service, &id)) return kIOReturnNoDevice;
    int pair[2];
    if (socketpair(AF_UNIX, SOCK_STREAM, 0, pair)) return kIOReturnNoResources;
    int yes = 1;
    setsockopt(pair[0], SOL_SOCKET, SO_NOSIGPIPE, &yes, sizeof(yes));
    setsockopt(pair[1], SOL_SOCKET, SO_NOSIGPIPE, &yes, sizeof(yes));
    fcntl(pair[0], F_SETFD, FD_CLOEXEC);
    char *args[] = {(char *)executable, "--usb-worker", NULL};
    char *env[] = {NULL};
    posix_spawn_file_actions_t actions;
    posix_spawnattr_t attr;
    posix_spawn_file_actions_init(&actions);
    posix_spawnattr_init(&attr);
    posix_spawnattr_setflags(&attr, POSIX_SPAWN_CLOEXEC_DEFAULT);
    posix_spawn_file_actions_adddup2(&actions, pair[1], STDIN_FILENO);
    pid_t pid = 0;
    int error = posix_spawn(&pid, executable, &actions, &attr, args, env);
    posix_spawnattr_destroy(&attr);
    posix_spawn_file_actions_destroy(&actions);
    close(pair[1]);
    if (!error) dispatch_async_f(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0),
                                 (void *)(intptr_t)pid, reap);
    IOReturn result = kIOReturnTimeout;
    if (error || !writeAll(pair[0], &id, sizeof(id)) ||
        !readAll(pair[0], &result, sizeof(result), 3000)) {
        close(pair[0]);
        return error ? kIOReturnNotReady : kIOReturnTimeout;
    }
    if (result) {
        close(pair[0]);
        return result;
    }
    *channel = pair[0];
    return kIOReturnSuccess;
}

IOReturn boltStop(int channel) {
    IOReturn result = kIOReturnTimeout;
    if (writeAll(channel, "R", 1)) {
        if (!readAll(channel, &result, sizeof(result), 3500)) result = kIOReturnTimeout;
    } else {
        result = kIOReturnNoDevice;
    }
    close(channel);
    return result;
}
