"""The weather, from Open-Meteo. Free, and needs no key."""
import json
import urllib.parse
import urllib.request
from pathlib import Path

from .config import setting

PLACES = "https://geocoding-api.open-meteo.com/v1/search?"
FORECAST = "https://api.open-meteo.com/v1/forecast?"


def home():
    """The city from the settings, else the one that names this Mac's time zone."""
    return setting("city") or Path("/etc/localtime").resolve().name.replace("_", " ")


def fetch(address, **query):
    with urllib.request.urlopen(address + urllib.parse.urlencode(query), timeout=6) as page:
        return json.load(page)


def report(city=""):
    places = fetch(PLACES, name=city or home(), count=1).get("results")
    if not places:
        return f"There is no place called {city}"
    place = places[0]
    found = fetch(FORECAST, latitude=place["latitude"], longitude=place["longitude"], timezone="auto", forecast_days=4,
                  current="temperature_2m,apparent_temperature,weather_code,wind_speed_10m",
                  daily="weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,sunset")
    return {"city": place["name"], "country": place.get("country"), "now": found["current"], "days": found["daily"]}
