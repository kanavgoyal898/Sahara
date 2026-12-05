#include "CSMC.h"

#include <IOKit/IOKitLib.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

// Layout of the AppleSMC user-client structure (selector 2, "handle yield").
typedef struct {
    char major, minor, build, reserved;
    uint16_t release;
} SMCVersion;

typedef struct {
    uint16_t version, length;
    uint32_t cpuPLimit, gpuPLimit, memPLimit;
} SMCPowerLimit;

typedef struct {
    uint32_t dataSize, dataType;
    char dataAttributes;
} SMCKeyInfo;

typedef struct {
    uint32_t key;
    SMCVersion version;
    SMCPowerLimit powerLimit;
    SMCKeyInfo keyInfo;
    char result, status, command;
    uint32_t data32;
    unsigned char bytes[32];
} SMCParam;

enum { kSMCHandleYield = 2, kSMCReadKey = 5, kSMCGetKeyInfo = 9 };

static uint32_t FourCC(const char *s) {
    return ((uint32_t)s[0] << 24) | ((uint32_t)s[1] << 16) | ((uint32_t)s[2] << 8) | (uint32_t)s[3];
}

/// Reads a numeric SMC key. Supports `flt ` (Apple Silicon), `fpe2` (Intel)
/// and `ui8 `. Returns 0 on success.
static int ReadKey(io_connect_t connection, const char *name, double *value) {
    SMCParam input = {0}, output = {0};
    size_t size = sizeof(SMCParam);

    input.key = FourCC(name);
    input.command = kSMCGetKeyInfo;
    if (IOConnectCallStructMethod(connection, kSMCHandleYield, &input, sizeof input, &output, &size) != KERN_SUCCESS
        || output.result != 0) {
        return -1;
    }

    input.keyInfo = output.keyInfo;
    input.command = kSMCReadKey;
    memset(&output, 0, sizeof output);
    size = sizeof(SMCParam);
    if (IOConnectCallStructMethod(connection, kSMCHandleYield, &input, sizeof input, &output, &size) != KERN_SUCCESS
        || output.result != 0) {
        return -1;
    }

    uint32_t type = input.keyInfo.dataType;
    if (type == FourCC("flt ")) {
        float f;
        memcpy(&f, output.bytes, sizeof f);
        *value = f;
    } else if (type == FourCC("fpe2")) {
        *value = ((output.bytes[0] << 8) | output.bytes[1]) / 4.0;
    } else if (type == FourCC("ui8 ")) {
        *value = output.bytes[0];
    } else {
        return -1;
    }
    return 0;
}

int SaharaReadFans(SaharaFan *fans, int capacity) {
    io_service_t service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
    if (service == IO_OBJECT_NULL) {
        return -1;
    }
    io_connect_t connection;
    kern_return_t opened = IOServiceOpen(service, mach_task_self(), 0, &connection);
    IOObjectRelease(service);
    if (opened != KERN_SUCCESS) {
        return -1;
    }

    double count = 0;
    if (ReadKey(connection, "FNum", &count) != 0) {
        count = 0;  // Fanless Mac, or no fan key.
    }

    int read = 0;
    for (int index = 0; index < (int)count && read < capacity && index < 10; index++) {
        char key[5];
        SaharaFan fan = {0};
        snprintf(key, sizeof key, "F%dAc", index);
        if (ReadKey(connection, key, &fan.actual) != 0) continue;
        snprintf(key, sizeof key, "F%dMn", index);
        if (ReadKey(connection, key, &fan.minimum) != 0) continue;
        snprintf(key, sizeof key, "F%dMx", index);
        if (ReadKey(connection, key, &fan.maximum) != 0) continue;
        fans[read++] = fan;
    }

    IOServiceClose(connection);
    return read;
}
