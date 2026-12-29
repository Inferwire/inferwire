#!/bin/sh
# Prints the header with your Inferwire key for the MCP connection, or nothing to add when there is no key.
key=$(tr -d '\r\n ' 2> /dev/null < "$HOME/.config/inferwire/key")
case "$key" in
iw_*[!0-9a-z_]*) echo '{}' ;;
iw_*) printf '{"Authorization":"Bearer %s"}\n' "$key" ;;
*) echo '{}' ;;
esac
