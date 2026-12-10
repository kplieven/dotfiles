#!/usr/bin/python3
"""Minimal themed weather module for Waybar via Open-Meteo."""

import datetime
import html
import json
import os
import sys
import time
import urllib.request
from pathlib import Path

CACHE_DIR = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache"))
LOC_CACHE = CACHE_DIR / "waybar-weather-loc.json"
DATA_CACHE = CACHE_DIR / "waybar-weather-data.json"
LOC_OVERRIDE = Path.home() / ".config/waybar/weather-location.json"
PALETTE_PATH = Path.home() / ".config/theme/current/palette.json"

DEFAULT_COLORS = {
    "fg": "#c8d3f5",
    "fg_sub": "#a9b8e8",
    "fg_dim": "#828bb8",
    "muted": "#636da6",
    "accent": "#82aaff",
    "accent2": "#c099ff",
    "red": "#ff757f",
    "yellow": "#ffc777",
    "blue": "#82aaff",
    "cyan": "#86e1fc",
    "sky": "#65bcff",
}


def load_colors() -> dict[str, str]:
    colors = dict(DEFAULT_COLORS)
    try:
        data = json.loads(PALETTE_PATH.read_text(encoding="utf-8"))
        palette = data.get("colors", {})
        for key in DEFAULT_COLORS:
            if isinstance(palette.get(key), str):
                colors[key] = palette[key]
    except Exception:
        pass
    return colors


COLORS = load_colors()

LOC_TTL = 6 * 3600
DATA_STALE_TTL = 2 * 3600
HTTP_TIMEOUT = 5

# WMO weather code -> (day_icon, night_icon, day_color_key, night_color_key, description)
WMO_MAP = {
    0:  ("󰖙", "󰖔", "yellow", "accent2", "Clear sky"),
    1:  ("󰖙", "󰖔", "yellow", "accent2", "Mainly clear"),
    2:  ("󰖕", "󰼱", "yellow", "accent2", "Partly cloudy"),
    3:  ("󰖐", "󰖐", "fg_sub", "fg_sub", "Overcast"),
    45: ("󰖑", "󰖑", "fg_dim", "fg_dim", "Fog"),
    48: ("󰖑", "󰖑", "fg_dim", "fg_dim", "Rime fog"),
    51: ("󰖗", "󰖗", "cyan", "cyan", "Light drizzle"),
    53: ("󰖗", "󰖗", "cyan", "cyan", "Drizzle"),
    55: ("󰖗", "󰖗", "blue", "blue", "Dense drizzle"),
    56: ("󰖗", "󰖗", "sky", "sky", "Freezing drizzle"),
    57: ("󰖗", "󰖗", "sky", "sky", "Dense freezing drizzle"),
    61: ("󰖗", "󰖗", "cyan", "cyan", "Light rain"),
    63: ("󰖗", "󰖗", "cyan", "cyan", "Rain"),
    65: ("󰖖", "󰖖", "blue", "blue", "Heavy rain"),
    66: ("󰖖", "󰖖", "sky", "sky", "Freezing rain"),
    67: ("󰖖", "󰖖", "sky", "sky", "Heavy freezing rain"),
    71: ("󰖘", "󰖘", "fg", "fg", "Light snow"),
    73: ("󰖘", "󰖘", "fg", "fg", "Snow"),
    75: ("󰖘", "󰖘", "fg", "fg", "Heavy snow"),
    77: ("󰖘", "󰖘", "fg", "fg", "Snow grains"),
    80: ("󰖗", "󰖗", "cyan", "cyan", "Light showers"),
    81: ("󰖗", "󰖗", "cyan", "cyan", "Rain showers"),
    82: ("󰖖", "󰖖", "blue", "blue", "Heavy showers"),
    85: ("󰖘", "󰖘", "fg", "fg", "Snow showers"),
    86: ("󰖘", "󰖘", "fg", "fg", "Heavy snow showers"),
    95: ("󰙾", "󰙾", "yellow", "yellow", "Thunderstorm"),
    96: ("󰙾", "󰙾", "yellow", "yellow", "Thunderstorm with hail"),
    99: ("󰙾", "󰙾", "red", "red", "Heavy thunderstorm"),
}


def fetch_json(url: str) -> dict:
    req = urllib.request.Request(url, headers={"User-Agent": "waybar-weather/1.0"})
    with urllib.request.urlopen(req, timeout=HTTP_TIMEOUT) as resp:
        return json.loads(resp.read().decode("utf-8"))


def get_location(force_refresh: bool = False) -> dict | None:
    if LOC_OVERRIDE.is_file():
        try:
            data = json.loads(LOC_OVERRIDE.read_text(encoding="utf-8"))
            if "lat" in data and "lon" in data:
                return {
                    "lat": float(data["lat"]),
                    "lon": float(data["lon"]),
                    "city": str(data.get("city", "Local")),
                }
        except Exception:
            pass

    if not force_refresh and LOC_CACHE.is_file():
        try:
            cached = json.loads(LOC_CACHE.read_text(encoding="utf-8"))
            if time.time() - cached.get("ts", 0) < LOC_TTL:
                return cached
        except Exception:
            pass

    loc = None
    try:
        info = fetch_json("https://ipinfo.io/json")
        lat_s, lon_s = info["loc"].split(",", 1)
        loc = {
            "lat": float(lat_s),
            "lon": float(lon_s),
            "city": info.get("city") or "Local",
            "ts": time.time(),
        }
    except Exception:
        try:
            info = fetch_json("https://ipwho.is/")
            if info.get("success"):
                loc = {
                    "lat": float(info["latitude"]),
                    "lon": float(info["longitude"]),
                    "city": info.get("city") or "Local",
                    "ts": time.time(),
                }
        except Exception:
            loc = None

    if loc:
        try:
            CACHE_DIR.mkdir(parents=True, exist_ok=True)
            LOC_CACHE.write_text(json.dumps(loc), encoding="utf-8")
        except Exception:
            pass
        return loc

    if LOC_CACHE.is_file():
        try:
            return json.loads(LOC_CACHE.read_text(encoding="utf-8"))
        except Exception:
            pass
    return None


def wmo_info(code: int, is_day: bool) -> tuple[str, str, str]:
    day_i, night_i, day_k, night_k, desc = WMO_MAP.get(
        code, ("󰖐", "󰖐", "fg_sub", "fg_sub", "Unknown")
    )
    return (day_i, COLORS[day_k], desc) if is_day else (night_i, COLORS[night_k], desc)


def fetch_weather(loc: dict) -> dict | None:
    url = (
        "https://api.open-meteo.com/v1/forecast"
        f"?latitude={loc['lat']:.4f}&longitude={loc['lon']:.4f}"
        "&current=temperature_2m,apparent_temperature,weather_code,is_day,"
        "wind_speed_10m,relative_humidity_2m"
        "&daily=weather_code,temperature_2m_max,temperature_2m_min,"
        "precipitation_probability_max"
        "&timezone=auto&forecast_days=3"
    )
    try:
        data = fetch_json(url)
        payload = {"loc": loc, "data": data, "ts": time.time()}
        try:
            CACHE_DIR.mkdir(parents=True, exist_ok=True)
            DATA_CACHE.write_text(json.dumps(payload), encoding="utf-8")
        except Exception:
            pass
        return payload
    except Exception:
        if DATA_CACHE.is_file():
            try:
                cached = json.loads(DATA_CACHE.read_text(encoding="utf-8"))
                if time.time() - cached.get("ts", 0) < DATA_STALE_TTL:
                    return cached
            except Exception:
                pass
        return None


def format_output(bundle: dict) -> dict:
    loc = bundle["loc"]
    data = bundle["data"]
    cur = data["current"]
    daily = data.get("daily", {})

    temp = round(cur["temperature_2m"])
    feels = round(cur["apparent_temperature"])
    humidity = round(cur["relative_humidity_2m"])
    wind = round(cur["wind_speed_10m"])
    code = int(cur["weather_code"])
    is_day = bool(cur.get("is_day", 1))

    icon, color, desc = wmo_info(code, is_day)
    city = html.escape(loc.get("city", "Local"))

    text = f"<span color='{color}' weight='normal' size='125%'>{icon}</span>  {temp}°"

    c = COLORS
    lines = [
        f"<span color='{c['fg']}'><b>{city}</b></span>  <span color='{c['muted']}'>·</span>  <span color='{c['fg_sub']}'>{desc}</span>",
        f"<span color='{c['fg']}'><b>{temp}°C</b></span>  <span color='{c['fg_dim']}'>(feels {feels}°C)</span>",
        f"<span color='{c['muted']}'>Humidity</span> <span color='{c['fg_sub']}'>{humidity}%</span>   "
        f"<span color='{c['muted']}'>Wind</span> <span color='{c['fg_sub']}'>{wind} km/h</span>",
    ]

    dates = daily.get("time", [])
    codes = daily.get("weather_code", [])
    mins = daily.get("temperature_2m_min", [])
    maxs = daily.get("temperature_2m_max", [])
    precips = daily.get("precipitation_probability_max", [])

    if dates:
        lines.append("")
        for idx, day_str in enumerate(dates[:3]):
            if idx == 0:
                label = "Today"
            else:
                try:
                    dt = datetime.date.fromisoformat(day_str)
                    label = dt.strftime("%a")
                except ValueError:
                    label = day_str
            d_icon, d_color, _ = wmo_info(int(codes[idx]), True)
            lo = f"{round(mins[idx]):>2}°"
            hi = f"{round(maxs[idx]):>2}°"
            pop = precips[idx]
            pop_str = f"{round(pop):>3}%" if pop is not None else "   —"
            label_color = c["accent"] if idx == 0 else c["fg_sub"]
            lines.append(
                f"<tt><span color='{label_color}'>{label:<5}</span>  </tt>"
                f"<span color='{d_color}' weight='normal'>{d_icon}</span>"
                f"<tt>  <span color='{c['fg_dim']}'>{lo}</span> / <span color='{c['fg']}'>{hi}</span>"
                f"  <span color='{c['cyan']}'>{pop_str}</span></tt>"
            )

    return {
        "text": text,
        "tooltip": "\n".join(lines),
        "class": "day" if is_day else "night",
    }


def main() -> int:
    force_loc = "--refresh-loc" in sys.argv
    loc = get_location(force_refresh=force_loc)
    if not loc:
        print(json.dumps({"text": ""}))
        return 0
    bundle = fetch_weather(loc)
    if not bundle:
        print(json.dumps({"text": ""}))
        return 0
    print(json.dumps(format_output(bundle), ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
