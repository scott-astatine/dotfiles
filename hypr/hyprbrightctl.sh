#!/usr/bin/env sh
set +e

usage="Usage: $0 [+] or [-]"

if [ "$#" -ne 1 ]; then
    echo "No direction parameter provided"
    echo "$usage"
    exit 1
fi

arg="$1"

if [ "$arg" == "help" ] || [ "$arg" == "--help" ] || [ "$arg" == "-h" ]; then
    echo "$usage"
    exit 0
fi

if [ "$arg" != "+" ] && [ "$arg" != "-" ]; then
    echo "Direction parameter must be '+' or '-'"
    echo $usage 
    exit 1
fi

direction=$arg

monitor_data=$(hyprctl monitors -j)
focused_name=$(echo $monitor_data | jq -r '.[] | select(.focused == true) | .name')

case "$focused_name" in
    eDP-*|LVDS-*)
        if [ "$direction" = "-" ]; then
            brightnessctl set 5%-
        else
            brightnessctl set +5%
        fi
        echo "$focused_name brightness set"
        ;;
    *)
        ddcutil --display=1 setvcp 10 "$direction" 10
        ;;
esac
