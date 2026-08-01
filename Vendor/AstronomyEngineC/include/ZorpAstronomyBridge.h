#ifndef ZORP_ASTRONOMY_BRIDGE_H
#define ZORP_ASTRONOMY_BRIDGE_H

typedef struct {
    int status;
    double altitude;
    double azimuth;
    double magnitude;
    double illuminated_fraction;
} ZorpBodyPosition;

typedef struct {
    int status;
    int kind;
    double peak_unix_seconds;
    double obscuration;
    double altitude;
} ZorpEclipseResult;

int ZorpAstronomyBodyPosition(
    int body_code,
    double unix_seconds,
    double latitude,
    double longitude,
    double height_meters,
    ZorpBodyPosition *result
);

double ZorpAstronomyAngularSeparation(
    int first_body_code,
    int second_body_code,
    double unix_seconds
);

int ZorpAstronomyNextLocalSolarEclipse(
    double unix_seconds,
    double latitude,
    double longitude,
    double height_meters,
    ZorpEclipseResult *result
);

int ZorpAstronomyNextLunarEclipse(
    double unix_seconds,
    double latitude,
    double longitude,
    double height_meters,
    ZorpEclipseResult *result
);

#endif
