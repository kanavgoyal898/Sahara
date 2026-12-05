#ifndef CIOHID_H
#define CIOHID_H

#include <CoreFoundation/CoreFoundation.h>

CF_ASSUME_NONNULL_BEGIN

/// Key under which each sensor's product name is stored.
extern const CFStringRef SaharaSensorNameKey;
/// Key under which each sensor's reading (CFNumber, degrees Celsius) is stored.
extern const CFStringRef SaharaSensorCelsiusKey;

/// Reads every HID temperature sensor exposed by the system.
///
/// Returns an array of dictionaries, each holding `SaharaSensorNameKey` and
/// `SaharaSensorCelsiusKey`. Returns NULL if the HID event system is unavailable.
/// Sensor names may repeat (several services can share a product name).
CFArrayRef _Nullable SaharaCopyTemperatureReadings(void) CF_RETURNS_RETAINED;

CF_ASSUME_NONNULL_END

#endif /* CIOHID_H */
