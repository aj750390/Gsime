#!/bin/bash

# Only strip the post_process_props block when both start and end markers exist in order
start_line=$(grep -n "ro.product.build.version.sdk" "$1" 2>/dev/null | head -n 1 | cut -d ":" -f 1)
end_line=$(grep -n "Auto-added by post_process_props.py" "$1" 2>/dev/null | head -n 1 | cut -d ":" -f 1)

if [ -z "$start_line" ] || [ -z "$end_line" ] || [ "$start_line" -ge "$end_line" ]; then
    cat "$1"
    exit 0
fi

flag=true
while IFS= read -r line; do
    case "$line" in
        *"ro.product.build.version.sdk"*) flag=false && echo "$line" && continue ;;
        *"Auto-added by post_process_props.py"*) flag=true && echo "$line" && continue ;;
    esac
    $flag && echo "$line"
done < "$1"
