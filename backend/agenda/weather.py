"""Weather forecasts from Open-Meteo behind a small provider interface."""

from __future__ import annotations

import json
import threading
import time
from datetime import date
from typing import Any, Callable
from urllib.parse import urlencode
from urllib.request import Request, urlopen


class WeatherError(RuntimeError):
    pass


def _fetch_json(url: str, timeout: int = 15) -> dict[str, Any]:
    request = Request(url, headers={"User-Agent": "Agenda/0.1"})
    with urlopen(request, timeout=timeout) as response:
        return json.load(response)


_WEATHER_CODES: dict[int, tuple[str, str]] = {
    0: ("Clear", "clear"),
    1: ("Mainly clear", "partly"),
    2: ("Partly cloudy", "partly"),
    3: ("Overcast", "cloudy"),
    45: ("Fog", "fog"),
    48: ("Rime fog", "fog"),
}


def _condition(code: Any) -> tuple[str, str]:
    try:
        value = int(code)
    except (TypeError, ValueError):
        return "Unknown", "cloudy"
    if value in _WEATHER_CODES:
        return _WEATHER_CODES[value]
    if 51 <= value <= 57:
        return "Drizzle", "drizzle"
    if 61 <= value <= 67:
        return "Rain", "rain"
    if 71 <= value <= 77:
        return "Snow", "snow"
    if 80 <= value <= 82:
        return "Rain showers", "rain"
    if 85 <= value <= 86:
        return "Snow showers", "snow"
    if 95 <= value <= 99:
        return "Thunderstorm", "thunder"
    return "Cloudy", "cloudy"


def _number(value: Any) -> int | None:
    if value is None:
        return None
    try:
        return int(round(float(value)))
    except (TypeError, ValueError):
        return None


def _clock(value: Any) -> str:
    text = str(value or "")
    if "T" in text:
        text = text.split("T", 1)[1]
    return text[:5]


class OpenMeteoProvider:
    """No-key Open-Meteo forecast and geocoding provider."""

    name = "open-meteo"

    def __init__(self, fetch_json: Callable[..., dict[str, Any]] | None = None):
        self.fetch_json = fetch_json or _fetch_json
        self._geocodes: dict[str, dict[str, Any]] = {}
        self._lock = threading.Lock()

    def geocode(self, location: str) -> dict[str, Any]:
        key = " ".join((location or "").split()).lower()
        if not key:
            raise WeatherError("Weather location is required")
        with self._lock:
            cached = self._geocodes.get(key)
        if cached is not None:
            return cached
        query = urlencode(
            {"name": location, "count": 1, "language": "en", "format": "json"}
        )
        data = self.fetch_json(
            "https://geocoding-api.open-meteo.com/v1/search?" + query
        )
        results = data.get("results") or []
        if not results:
            raise WeatherError(f"Weather location not found: {location}")
        item = results[0]
        result = {
            "name": str(item.get("name") or location),
            "region": str(item.get("admin1") or ""),
            "country": str(item.get("country") or ""),
            "latitude": item.get("latitude"),
            "longitude": item.get("longitude"),
        }
        with self._lock:
            self._geocodes[key] = result
        return result

    def _forecast(
        self, located: dict[str, Any], start: date, end: date, today: date,
        include_temperatures: bool,
    ) -> dict[str, Any]:
        past_days = max(0, min(92, (today - start).days))
        forecast_days = max(1, min(16, (end - today).days + 1))
        daily = (
            "weather_code,temperature_2m_max,temperature_2m_min,"
            "precipitation_probability_max,wind_speed_10m_max,sunrise,sunset"
            if include_temperatures else "sunrise,sunset"
        )
        query = urlencode({
            "latitude": located["latitude"],
            "longitude": located["longitude"],
            "daily": daily,
            "temperature_unit": "fahrenheit",
            "wind_speed_unit": "mph",
            "timezone": "auto",
            "past_days": past_days,
            "forecast_days": forecast_days,
        })
        return self.fetch_json(
            "https://api.open-meteo.com/v1/forecast?" + query
        )

    def fetch(
        self,
        weather_location: str,
        astronomy_location: str,
        start: date,
        end: date,
        today: date | None = None,
    ) -> dict[str, Any]:
        today = today or date.today()
        weather = self.geocode(weather_location)
        astronomy_text = (astronomy_location or "").strip()
        same_astronomy = (
            not astronomy_text
            or " ".join(astronomy_text.split()).lower()
            == " ".join(weather_location.split()).lower()
        )
        astronomy = weather if same_astronomy else self.geocode(astronomy_text)

        weather_data = self._forecast(
            weather, start, end, today, include_temperatures=True
        )
        daily = weather_data.get("daily") or {}
        times = daily.get("time") or []
        days: dict[str, Any] = {}
        for index, day in enumerate(times):
            high = _number(_at(daily.get("temperature_2m_max"), index))
            low = _number(_at(daily.get("temperature_2m_min"), index))
            if high is None or low is None:
                continue
            code = _at(daily.get("weather_code"), index)
            condition, icon = _condition(code)
            days[str(day)] = {
                "code": code,
                "condition": condition,
                "icon": icon,
                "high": high,
                "low": low,
                "precipitation": _number(
                    _at(daily.get("precipitation_probability_max"), index)
                ),
                "wind": _number(_at(daily.get("wind_speed_10m_max"), index)),
                "sunrise": _clock(_at(daily.get("sunrise"), index)),
                "sunset": _clock(_at(daily.get("sunset"), index)),
            }

        if not same_astronomy:
            astronomy_data = self._forecast(
                astronomy, start, end, today, include_temperatures=False
            )
            astronomy_daily = astronomy_data.get("daily") or {}
            for index, day in enumerate(astronomy_daily.get("time") or []):
                report = days.get(str(day))
                if report is None:
                    continue
                report["sunrise"] = _clock(
                    _at(astronomy_daily.get("sunrise"), index)
                )
                report["sunset"] = _clock(
                    _at(astronomy_daily.get("sunset"), index)
                )

        if not days:
            raise WeatherError("No weather forecast is available for this range")
        return {
            "provider": self.name,
            "location": weather,
            "astronomy_location": astronomy,
            "days": days,
        }


def _at(values: Any, index: int) -> Any:
    if not isinstance(values, list) or index >= len(values):
        return None
    return values[index]


class WeatherService:
    """Provider registry with a short-lived in-memory cache."""

    def __init__(
        self,
        providers: dict[str, Any] | None = None,
        cache_ttl: int = 900,
        clock: Callable[[], float] | None = None,
    ):
        self.providers = providers or {"open-meteo": OpenMeteoProvider()}
        self.cache_ttl = cache_ttl
        self.clock = clock or time.monotonic
        self._cache: dict[tuple[Any, ...], tuple[float, dict[str, Any]]] = {}
        self._lock = threading.Lock()

    def get_forecast(
        self,
        provider: str,
        weather_location: str,
        astronomy_location: str,
        start: date,
        end: date,
        today: date | None = None,
    ) -> dict[str, Any]:
        provider_name = (provider or "open-meteo").lower()
        implementation = self.providers.get(provider_name)
        if implementation is None:
            raise WeatherError(f"Unknown weather provider: {provider_name}")
        today = today or date.today()
        key = (
            provider_name,
            " ".join((weather_location or "").split()).lower(),
            " ".join((astronomy_location or "").split()).lower(),
            start.isoformat(),
            end.isoformat(),
            today.isoformat(),
        )
        now = self.clock()
        with self._lock:
            cached = self._cache.get(key)
            if cached is not None and now - cached[0] < self.cache_ttl:
                return cached[1]
        result = implementation.fetch(
            weather_location, astronomy_location, start, end, today=today
        )
        with self._lock:
            self._cache[key] = (now, result)
        return result
