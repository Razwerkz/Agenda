from datetime import date

import pytest

from agenda.weather import OpenMeteoProvider, WeatherError, WeatherService


GEOCODE = {
    "results": [
        {
            "name": "Louisville",
            "admin1": "Kentucky",
            "country": "United States",
            "latitude": 38.25,
            "longitude": -85.76,
        }
    ]
}

FORECAST = {
    "daily": {
        "time": ["2026-12-06", "2026-12-07"],
        "weather_code": [0, 61],
        "temperature_2m_max": [52.4, 61.2],
        "temperature_2m_min": [37.6, 45.1],
        "precipitation_probability_max": [0, 80],
        "wind_speed_10m_max": [6.2, 12.4],
        "sunrise": ["2026-12-06T07:32", "2026-12-07T07:33"],
        "sunset": ["2026-12-06T17:22", "2026-12-07T17:22"],
    }
}

ASTRONOMY = {
    "daily": {
        "time": ["2026-12-06", "2026-12-07"],
        "sunrise": ["2026-12-06T07:10", "2026-12-07T07:11"],
        "sunset": ["2026-12-06T17:40", "2026-12-07T17:40"],
    }
}


class FakeFetch:
    def __init__(self):
        self.calls = []

    def __call__(self, url, timeout=15):
        self.calls.append(url)
        if "geocoding-api" in url:
            return GEOCODE
        if "daily=sunrise" in url and "temperature_2m" not in url:
            return ASTRONOMY
        return FORECAST


def test_forecast_maps_weather_codes_temperatures_and_sun_times():
    fetch = FakeFetch()
    provider = OpenMeteoProvider(fetch_json=fetch)
    result = provider.fetch(
        "Louisville, KY", "", date(2026, 12, 6), date(2026, 12, 7),
        today=date(2026, 12, 6),
    )
    assert result["provider"] == "open-meteo"
    assert result["location"]["name"] == "Louisville"
    assert result["days"]["2026-12-06"] == {
        "code": 0,
        "condition": "Clear",
        "icon": "clear",
        "high": 52,
        "low": 38,
        "precipitation": 0,
        "wind": 6,
        "sunrise": "07:32",
        "sunset": "17:22",
    }
    assert result["days"]["2026-12-07"]["condition"] == "Rain"
    assert result["days"]["2026-12-07"]["icon"] == "rain"
    assert result["days"]["2026-12-07"]["high"] == 61
    assert result["days"]["2026-12-07"]["low"] == 45
    assert result["days"]["2026-12-07"]["precipitation"] == 80
    assert result["days"]["2026-12-07"]["wind"] == 12


def test_separate_astronomy_location_merges_sun_times():
    fetch = FakeFetch()
    provider = OpenMeteoProvider(fetch_json=fetch)
    result = provider.fetch(
        "Louisville, KY", "Frankfort, KY",
        date(2026, 12, 6), date(2026, 12, 7),
        today=date(2026, 12, 6),
    )
    assert result["astronomy_location"]["name"] == "Louisville"
    assert result["days"]["2026-12-06"]["sunrise"] == "07:10"
    assert result["days"]["2026-12-06"]["sunset"] == "17:40"
    forecast_calls = [u for u in fetch.calls if "api.open-meteo.com/v1/forecast" in u]
    assert len(forecast_calls) == 2
    assert "daily=sunrise" in forecast_calls[1]


def test_same_astronomy_location_uses_one_forecast_call():
    fetch = FakeFetch()
    provider = OpenMeteoProvider(fetch_json=fetch)
    result = provider.fetch(
        "Louisville", "louisville ",
        date(2026, 12, 6), date(2026, 12, 6),
        today=date(2026, 12, 6),
    )
    assert result["days"]["2026-12-06"]["sunrise"] == "07:32"
    forecast_calls = [u for u in fetch.calls if "api.open-meteo.com/v1/forecast" in u]
    assert len(forecast_calls) == 1


def test_unknown_location_raises():
    provider = OpenMeteoProvider(
        fetch_json=lambda url, timeout=15: {"results": []}
    )
    with pytest.raises(WeatherError, match="not found"):
        provider.fetch(
            "Nowhere", "", date(2026, 12, 6), date(2026, 12, 6),
            today=date(2026, 12, 6),
        )


def test_weather_service_caches_repeated_forecasts():
    fetch = FakeFetch()
    service = WeatherService(
        {"open-meteo": OpenMeteoProvider(fetch_json=fetch)}, cache_ttl=900
    )
    first = service.get_forecast(
        "open-meteo", "Louisville", "", date(2026, 12, 6),
        date(2026, 12, 6), today=date(2026, 12, 6),
    )
    second = service.get_forecast(
        "open-meteo", "Louisville", "", date(2026, 12, 6),
        date(2026, 12, 6), today=date(2026, 12, 6),
    )
    assert first == second
    assert len([u for u in fetch.calls if "geocoding" in u]) == 1
