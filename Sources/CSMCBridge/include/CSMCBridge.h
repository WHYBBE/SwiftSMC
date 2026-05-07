#ifndef CSMCBRIDGE_H
#define CSMCBRIDGE_H

#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <stdint.h>

#define CSMC_MAX_DATA_SIZE 32

typedef struct {
    uint32_t dataSize;
    uint32_t dataType;
    uint8_t dataAttributes;
} CSMCKeyInfo;

typedef struct {
    uint32_t key;
    uint8_t vers[6];
    uint16_t pLimitVersion;
    uint16_t pLimitLength;
    uint32_t cpuPLimit;
    uint32_t gpuPLimit;
    uint32_t memPLimit;
    CSMCKeyInfo keyInfo;
    uint8_t result;
    uint8_t status;
    uint8_t data8;
    uint32_t data32;
    uint8_t bytes[CSMC_MAX_DATA_SIZE];
} CSMCKeyData;

typedef struct {
    char key[5];
    uint32_t dataSize;
    char dataType[5];
    uint8_t bytes[CSMC_MAX_DATA_SIZE];
} CSMCValue;

typedef struct {
    char *currents;
    char *voltages;
    char *thermals;
} CSMCHIDSensorData;

kern_return_t csmc_open(io_connect_t *conn);
kern_return_t csmc_close(io_connect_t conn);
kern_return_t csmc_call(io_connect_t conn, uint32_t index, const CSMCKeyData *input, CSMCKeyData *output);
kern_return_t csmc_read_key(io_connect_t conn, const char *key, CSMCValue *value);

char *csmc_hid_currents(void);
char *csmc_hid_voltages(void);
char *csmc_hid_thermals(void);
CSMCHIDSensorData csmc_hid_all(void);
void csmc_free(void *ptr);

#endif
