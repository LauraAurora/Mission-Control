#include "ZorpAstronomyBridge.h"
#include "astronomy.h"
#include <math.h>
#include <time.h>

static astro_body_t ZorpBodyFromCode(int code)
{
    switch (code)
    {
        case 0: return BODY_MERCURY;
        case 1: return BODY_VENUS;
        case 2: return BODY_MARS;
        case 3: return BODY_JUPITER;
        case 4: return BODY_SATURN;
        case 5: return BODY_MOON;
        case 6: return BODY_SUN;
        default: return BODY_INVALID;
    }
}

static astro_time_t ZorpTimeFromUnix(double unix_seconds)
{
    time_t whole_seconds = (time_t)floor(unix_seconds);
    double fractional_seconds = unix_seconds - (double)whole_seconds;
    struct tm utc;
    gmtime_r(&whole_seconds, &utc);
    return Astronomy_MakeTime(
        utc.tm_year + 1900,
        utc.tm_mon + 1,
        utc.tm_mday,
        utc.tm_hour,
        utc.tm_min,
        (double)utc.tm_sec + fractional_seconds
    );
}

static double ZorpUnixFromTime(astro_time_t time)
{
    return 946728000.0 + time.ut * 86400.0;
}

static astro_observer_t ZorpObserver(
    double latitude,
    double longitude,
    double height_meters
)
{
    astro_observer_t observer;
    observer.latitude = latitude;
    observer.longitude = longitude;
    observer.height = height_meters;
    return observer;
}

int ZorpAstronomyBodyPosition(
    int body_code,
    double unix_seconds,
    double latitude,
    double longitude,
    double height_meters,
    ZorpBodyPosition *result
)
{
    astro_body_t body;
    astro_time_t time;
    astro_observer_t observer;
    astro_equatorial_t equatorial;
    astro_horizon_t horizon;
    astro_illum_t illumination;

    if (result == NULL)
        return ASTRO_INVALID_PARAMETER;

    body = ZorpBodyFromCode(body_code);
    if (body == BODY_INVALID)
        return ASTRO_INVALID_BODY;

    time = ZorpTimeFromUnix(unix_seconds);
    observer = ZorpObserver(latitude, longitude, height_meters);
    equatorial = Astronomy_Equator(
        body,
        &time,
        observer,
        EQUATOR_OF_DATE,
        ABERRATION
    );
    if (equatorial.status != ASTRO_SUCCESS)
    {
        result->status = equatorial.status;
        return equatorial.status;
    }

    horizon = Astronomy_Horizon(
        &time,
        observer,
        equatorial.ra,
        equatorial.dec,
        REFRACTION_NORMAL
    );

    result->status = ASTRO_SUCCESS;
    result->altitude = horizon.altitude;
    result->azimuth = horizon.azimuth;

    if (body == BODY_SUN)
    {
        result->magnitude = -26.74;
        result->illuminated_fraction = 1.0;
    }
    else
    {
        illumination = Astronomy_Illumination(body, time);
        if (illumination.status != ASTRO_SUCCESS)
        {
            result->status = illumination.status;
            return illumination.status;
        }
        result->magnitude = illumination.mag;
        result->illuminated_fraction = illumination.phase_fraction;
    }

    return ASTRO_SUCCESS;
}

double ZorpAstronomyAngularSeparation(
    int first_body_code,
    int second_body_code,
    double unix_seconds
)
{
    astro_body_t first = ZorpBodyFromCode(first_body_code);
    astro_body_t second = ZorpBodyFromCode(second_body_code);
    astro_time_t time = ZorpTimeFromUnix(unix_seconds);
    astro_vector_t first_vector;
    astro_vector_t second_vector;
    astro_angle_result_t angle;

    if (first == BODY_INVALID || second == BODY_INVALID)
        return NAN;

    first_vector = Astronomy_GeoVector(first, time, ABERRATION);
    second_vector = Astronomy_GeoVector(second, time, ABERRATION);
    if (first_vector.status != ASTRO_SUCCESS ||
        second_vector.status != ASTRO_SUCCESS)
        return NAN;

    angle = Astronomy_AngleBetween(first_vector, second_vector);
    return angle.status == ASTRO_SUCCESS ? angle.angle : NAN;
}

int ZorpAstronomyNextLocalSolarEclipse(
    double unix_seconds,
    double latitude,
    double longitude,
    double height_meters,
    ZorpEclipseResult *result
)
{
    astro_time_t time;
    astro_observer_t observer;
    astro_local_solar_eclipse_t eclipse;

    if (result == NULL)
        return ASTRO_INVALID_PARAMETER;

    time = ZorpTimeFromUnix(unix_seconds);
    observer = ZorpObserver(latitude, longitude, height_meters);
    eclipse = Astronomy_SearchLocalSolarEclipse(time, observer);
    result->status = eclipse.status;
    if (eclipse.status != ASTRO_SUCCESS)
        return eclipse.status;

    result->kind = eclipse.kind;
    result->peak_unix_seconds = ZorpUnixFromTime(eclipse.peak.time);
    result->obscuration = eclipse.obscuration;
    result->altitude = eclipse.peak.altitude;
    return ASTRO_SUCCESS;
}

int ZorpAstronomyNextLunarEclipse(
    double unix_seconds,
    double latitude,
    double longitude,
    double height_meters,
    ZorpEclipseResult *result
)
{
    astro_time_t time;
    astro_observer_t observer;
    astro_lunar_eclipse_t eclipse;
    astro_equatorial_t equatorial;
    astro_horizon_t horizon;

    if (result == NULL)
        return ASTRO_INVALID_PARAMETER;

    time = ZorpTimeFromUnix(unix_seconds);
    observer = ZorpObserver(latitude, longitude, height_meters);
    eclipse = Astronomy_SearchLunarEclipse(time);
    result->status = eclipse.status;
    if (eclipse.status != ASTRO_SUCCESS)
        return eclipse.status;

    equatorial = Astronomy_Equator(
        BODY_MOON,
        &eclipse.peak,
        observer,
        EQUATOR_OF_DATE,
        ABERRATION
    );
    if (equatorial.status != ASTRO_SUCCESS)
    {
        result->status = equatorial.status;
        return equatorial.status;
    }
    horizon = Astronomy_Horizon(
        &eclipse.peak,
        observer,
        equatorial.ra,
        equatorial.dec,
        REFRACTION_NORMAL
    );

    result->kind = eclipse.kind;
    result->peak_unix_seconds = ZorpUnixFromTime(eclipse.peak);
    result->obscuration = eclipse.obscuration;
    result->altitude = horizon.altitude;
    return ASTRO_SUCCESS;
}
