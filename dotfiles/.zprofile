# No analytics pings
export HOMEBREW_NO_ANALYTICS=1

fpath+=("/opt/homebrew/share/zsh/site-functions")

eval "$(/opt/homebrew/bin/brew shellenv)"

# Prefer homebrew's curl over the system one. curl is keg-only, so this is the
# only way to get it; openssl comes from the linked prefix already.
export PATH="$HOMEBREW_PREFIX/opt/curl/bin:$PATH"
