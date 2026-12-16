#!/bin/bash
# Pubblica una nuova versione di Finder MTP:
#   1. crea DMG e PKG (scripts/crea-distribuzione.sh)
#   2. crea la release vX.Y.Z su GitHub (APP_REPO) e vi allega DMG e PKG
#   3. aggiorna Casks/<CASK_NAME>.rb nel tap Homebrew (TAP_REPO)
#
# Uso:
#   ./scripts/pubblica.sh            pubblica (chiede conferma prima di inviare)
#   ./scripts/pubblica.sh --prova    prepara tutto e mostra cosa farebbe, senza pubblicare
#   ./scripts/pubblica.sh --note "Testo delle novità"
#
# La versione è quella impostata in Xcode (target FinderMTP › General › Version).
# Requisiti: GitHub CLI installato e autenticato ->  brew install gh && gh auth login
# Configurazione: scripts/pubblica.conf
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT="$PWD"

PROVA=0
NOTE=""
while [ $# -gt 0 ]; do
    case "$1" in
        --prova) PROVA=1 ;;
        --note) shift; NOTE="${1:-}" ;;
        -h|--help) sed -n '2,15p' "$0"; exit 0 ;;
        *) echo "Opzione sconosciuta: $1" >&2; exit 1 ;;
    esac
    shift
done

# ---------- Configurazione ----------
source "$ROOT/scripts/pubblica.conf"
if [[ "$APP_REPO" == UTENTE/* || "$TAP_REPO" == UTENTE/* ]]; then
    echo "Imposta APP_REPO e TAP_REPO in scripts/pubblica.conf (ora contengono ancora UTENTE)." >&2
    [ "$PROVA" = 1 ] || exit 1
    echo "(modalità prova: continuo comunque)"
fi
if [[ "${TAP_REPO#*/}" != homebrew-* ]]; then
    echo "Il nome del repository del tap deve iniziare con \"homebrew-\" (ora: $TAP_REPO)." >&2
    exit 1
fi
TAP_OWNER="${TAP_REPO%%/*}"
TAP_SHORT="${TAP_REPO#*/homebrew-}"

# ---------- Controlli su gh ----------
if [ "$PROVA" = 0 ]; then
    if ! command -v gh >/dev/null; then
        echo "GitHub CLI non trovato. Installa con:  brew install gh && gh auth login" >&2
        exit 1
    fi
    gh auth status >/dev/null 2>&1 || { echo "gh non è autenticato. Esegui:  gh auth login" >&2; exit 1; }
    gh repo view "$APP_REPO" >/dev/null || { echo "Repository $APP_REPO non raggiungibile." >&2; exit 1; }
    gh repo view "$TAP_REPO" >/dev/null || { echo "Repository $TAP_REPO non raggiungibile." >&2; exit 1; }
fi

# ---------- 1. Build ----------
"$ROOT/scripts/crea-distribuzione.sh"

APP="$ROOT/build/DerivedData/Build/Products/Release/FinderMTP.app"
plist() { /usr/libexec/PlistBuddy -c "Print $1" "$APP/Contents/Info.plist"; }
VERSION=$(plist CFBundleShortVersionString)
BUNDLE_ID=$(plist CFBundleIdentifier)
MIN_MACOS=$(plist LSMinimumSystemVersion)
TAG="v$VERSION"
DMG="$ROOT/dist/FinderMTP-$VERSION.dmg"
PKG="$ROOT/dist/FinderMTP-$VERSION.pkg"
SHA256=$(shasum -a 256 "$DMG" | awk '{print $1}')

if [ "$PROVA" = 0 ] && gh release view "$TAG" --repo "$APP_REPO" >/dev/null 2>&1; then
    echo "La release $TAG esiste già su $APP_REPO: aumenta la versione in Xcode prima di pubblicare." >&2
    exit 1
fi

# Versione minima di macOS nel formato dei cask
case "${MIN_MACOS%%.*}" in
    13) MACOS_SYM=":ventura" ;;
    14) MACOS_SYM=":sonoma" ;;
    15) MACOS_SYM=":sequoia" ;;
    26) MACOS_SYM=":tahoe" ;;
    27) MACOS_SYM=":tahoe" ;;
    *)  MACOS_SYM=":sequoia" ;;
esac

# ---------- 2. Cask ----------
CASK_FILE="$ROOT/dist/$CASK_NAME.rb"
cat > "$CASK_FILE" <<EOF
cask "$CASK_NAME" do
  version "$VERSION"
  sha256 "$SHA256"

  url "https://github.com/$APP_REPO/releases/download/v#{version}/FinderMTP-#{version}.dmg"
  name "Finder MTP"
  desc "Browse the files of an Android phone over USB (MTP) like in the Finder"
  homepage "https://github.com/$APP_REPO"

  depends_on macos: $MACOS_SYM

  app "FinderMTP.app"

  zap trash: [
    "~/Library/Preferences/$BUNDLE_ID.plist",
    "~/Library/Saved Application State/$BUNDLE_ID.savedState",
  ]
end
EOF

[ -n "$NOTE" ] || NOTE="Finder MTP $VERSION"

echo
echo "Versione:  $VERSION  (tag $TAG)"
echo "Release:   https://github.com/$APP_REPO/releases/tag/$TAG"
echo "Allegati:  $(basename "$DMG"), $(basename "$PKG")"
echo "Cask:      $TAP_REPO › Casks/$CASK_NAME.rb  (sha256 $SHA256)"
echo "Install.:  brew install --cask $TAP_OWNER/$TAP_SHORT/$CASK_NAME"
echo

if [ "$PROVA" = 1 ]; then
    echo "Modalità prova: nulla è stato pubblicato. Cask generato in dist/$CASK_NAME.rb:"
    echo "----------------------------------------"
    cat "$CASK_FILE"
    exit 0
fi

read -r -p "Pubblicare? [s/N] " RISPOSTA
[[ "$RISPOSTA" =~ ^[sS]$ ]] || { echo "Annullato."; exit 0; }

# ---------- 3. Release su GitHub ----------
echo "▸ Creazione della release ${TAG}…"
gh release create "$TAG" "$DMG" "$PKG" \
    --repo "$APP_REPO" --title "Finder MTP $VERSION" --notes "$NOTE"

# Il DMG deve essere scaricabile prima di aggiornare il cask.
URL="https://github.com/$APP_REPO/releases/download/$TAG/FinderMTP-$VERSION.dmg"
REMOTE_SHA=$(curl -fsSL "$URL" | shasum -a 256 | awk '{print $1}')
if [ "$REMOTE_SHA" != "$SHA256" ]; then
    echo "Il DMG scaricato da GitHub non corrisponde (sha256 $REMOTE_SHA). Cask NON aggiornato." >&2
    exit 1
fi

# ---------- 4. Aggiornamento del tap ----------
echo "▸ Aggiornamento di Casks/${CASK_NAME}.rb in ${TAP_REPO}…"
CASK_PATH="Casks/$CASK_NAME.rb"
EXISTING_SHA=$(gh api "repos/$TAP_REPO/contents/$CASK_PATH" --jq .sha 2>/dev/null || true)
ARGS=(-X PUT "repos/$TAP_REPO/contents/$CASK_PATH"
      -f message="$CASK_NAME $VERSION"
      -f content="$(base64 < "$CASK_FILE")")
[ -n "$EXISTING_SHA" ] && ARGS+=(-f sha="$EXISTING_SHA")
gh api "${ARGS[@]}" >/dev/null

echo
echo "✔ Pubblicato Finder MTP $VERSION"
echo "  Gli utenti installano con:  brew install --cask $TAP_OWNER/$TAP_SHORT/$CASK_NAME"
echo "  e aggiornano con:          brew upgrade --cask $CASK_NAME"
