#!/bin/bash
thispath="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "$thispath/../MIUI/debloat.sh" "$@"
