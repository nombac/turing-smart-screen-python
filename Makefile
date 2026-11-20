# --- 共通 ---
PORT       ?= AUTO
BRIGHTNESS ?= 25
LANDSCAPE  ?=
RESET      ?=
SNAPSHOT   ?=

# --- Weather共通 (clock / forecast / history) ---
WEATHER_PROVIDER ?= weatherapi
LOCATION         ?=

# --- clock固有 ---
EXCLUDE_WEATHER ?=
TEMP_SUBINFO    ?=
CLOCK_LANG      ?=

# --- forecast固有 ---
NO_FETCH_HISTORY ?=

# --- start固有 ---
ROTATE180 ?=

# --- sysmon固有 ---
TOP_LEFT     ?=
TOP_RIGHT    ?=
BOTTOM_LEFT  ?=
BOTTOM_RIGHT ?=

_COMMON   = $(if $(SNAPSHOT),--snapshot) \
            --port $(PORT) \
            --brightness $(BRIGHTNESS) \
            $(if $(LANDSCAPE),--landscape) \
            $(if $(RESET),--reset)

_WEATHER  = --weather-provider $(WEATHER_PROVIDER) \
            $(if $(LOCATION),--location $(LOCATION))

_CLOCK    = $(if $(EXCLUDE_WEATHER),--exclude-weather) \
            $(if $(TEMP_SUBINFO),--temp-subinfo $(TEMP_SUBINFO)) \
            $(if $(CLOCK_LANG),--lang $(CLOCK_LANG))

_FORECAST = $(if $(NO_FETCH_HISTORY),--no-fetch-history)

_SYSMON   = $(if $(TOP_LEFT),--top-left $(TOP_LEFT)) \
            $(if $(TOP_RIGHT),--top-right $(TOP_RIGHT)) \
            $(if $(BOTTOM_LEFT),--bottom-left $(BOTTOM_LEFT)) \
            $(if $(BOTTOM_RIGHT),--bottom-right $(BOTTOM_RIGHT))

.PHONY: clock forecast sysmon history start stop forecast-restart weather-restart

clock:
	/opt/local/bin/python3 turing_weather_clock.py $(_COMMON) $(_WEATHER) $(_CLOCK)

forecast:
	/opt/local/bin/python3 turing_weather_forecast_monitor.py $(_COMMON) $(_WEATHER) $(_FORECAST)

sysmon:
	/opt/local/bin/python3 turing_system_monitor.py $(_COMMON) $(_SYSMON)

history:
	/opt/local/bin/python3 turing_weather_history_collector.py $(if $(LOCATION),--location $(LOCATION))

CLOCK_PORT    = /dev/cu.usbmodemUSB35INCHIPSV21
FORECAST_PORT = $(shell /opt/local/bin/python3 -c "from serial.tools.list_ports import comports; print(*[p.device for p in comports() if p.serial_number == 'USB35INCHIPSV2' and p.device.startswith('/dev/cu.') and p.device != '$(CLOCK_PORT)'])")

WEATHER_PROCESS_PATTERN  = turing_(weather_clock|weather_forecast_monitor|weather_history_collector)\.py
FORECAST_PROCESS_PATTERN = turing_weather_forecast_monitor\.py

define check_forecast_port
	@test $(words $(FORECAST_PORT)) -eq 1 || { echo "forecast用ポートが一意に決まりません: '$(FORECAST_PORT)'" >&2; exit 1; }
endef

define start_forecast
	wsh run -X -- env WEATHERAPI_KEY="$$WEATHERAPI_KEY" OPENWEATHER_API_KEY="$$OPENWEATHER_API_KEY" make forecast NO_FETCH_HISTORY=1 LANDSCAPE=$(if $(ROTATE180),1) PORT=$(FORECAST_PORT)
endef

# 終了を待ってから起動しないと、シリアルポートが解放される前に再オープンしてしまう
define stop_and_wait
	pkill -f '$(1)'
	while pgrep -f '$(1)' >/dev/null; do sleep 0.2; done
endef

start:
	$(check_forecast_port)
	wsh run -X -- env WEATHERAPI_KEY="$$WEATHERAPI_KEY" OPENWEATHER_API_KEY="$$OPENWEATHER_API_KEY" make history
	$(start_forecast)
	wsh run -X -- make clock LANDSCAPE=$(if $(ROTATE180),,1) CLOCK_LANG=ja WEATHER_PROVIDER=weathernews PORT=$(CLOCK_PORT)

stop:
	pkill -f '$(WEATHER_PROCESS_PATTERN)'

forecast-restart:
	$(check_forecast_port)
	$(call stop_and_wait,$(FORECAST_PROCESS_PATTERN))
	$(start_forecast)

weather-restart:
	$(check_forecast_port)
	$(call stop_and_wait,$(WEATHER_PROCESS_PATTERN))
	$(MAKE) start
