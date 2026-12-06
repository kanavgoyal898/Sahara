#ifndef CSMC_H
#define CSMC_H

/// One fan's speeds, in revolutions per minute.
typedef struct {
    double actual;
    double minimum;
    double maximum;
} SaharaFan;

/// Reads fan speeds from the System Management Controller (no root needed).
///
/// Fills up to `capacity` entries of `fans` and returns how many were read:
/// 0 on fanless Macs, or -1 if the SMC could not be opened.
int SaharaReadFans(SaharaFan *fans, int capacity);

#endif /* CSMC_H */
