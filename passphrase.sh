#!/usr/bin/env bash
# passphrase.sh — phrases de passe FR, ASCII pur, keymap-agnostic, ≤38 chars
# Lettres bannies : a q w z m  (positions AZERTY↔QWERTY↔QWERTZ différentes)
# Source : Lexique 4.00 — Boris New & Christophe Pallier (lexique.org)
#
# Colonnes Lexique 4.00 :
#   $1  = 1_Mot      $5  = 5_Cgram      $10 = 10_FreqMot (occ/million, décimal)

CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/passphrase_fr"
CACHE_FILE="$CACHE_DIR/mots.txt"
CACHE_TTL=$((30 * 24 * 3600))
LEXIQUE_URL="http://www.lexique.org/databases/Lexique400/Lexique400.tsv"

NBMOTS=4
SEP="-"
MAJUSCULE=1
CHIFFRE=1
MAXLEN=38
FORCE_REFRESH=0

usage() {
  cat <<EOF
Usage: $(basename "$0") [OPTIONS]

  -n N    Nombre de mots  (défaut: $NBMOTS, min: 2, max: 10)
  -s SEP  Séparateur      (défaut: "$SEP")
  -m      Pas de majuscule
  -c      Pas de chiffre
  -r      Forcer le rechargement du dictionnaire
  -h      Aide

Lettres exclues : a q w z m  (positions différentes selon le keymap)
Longueur max   : ${MAXLEN} caractères
Source         : Lexique 4.00 — lexique.org
EOF
  exit 0
}

while getopts "n:s:mcrh" opt; do
  case $opt in
    n) NBMOTS=$OPTARG ;;
    s) SEP=$OPTARG ;;
    m) MAJUSCULE=0 ;;
    c) CHIFFRE=0 ;;
    r) FORCE_REFRESH=1 ;;
    h) usage ;;
    *) usage ;;
  esac
done

[[ $NBMOTS -lt 2 ]] && NBMOTS=2
[[ $NBMOTS -gt 10 ]] && NBMOTS=10

charger_dico() {
  local maintenant
  maintenant=$(date +%s)
  local besoin_refresh=0

  if   [[ $FORCE_REFRESH -eq 1 ]]; then besoin_refresh=1
  elif [[ ! -f "$CACHE_FILE"   ]]; then besoin_refresh=1
  else
    local mtime
    mtime=$(stat -c %Y "$CACHE_FILE" 2>/dev/null || stat -f %m "$CACHE_FILE" 2>/dev/null)
    (( maintenant - mtime > CACHE_TTL )) && besoin_refresh=1
  fi

  if [[ $besoin_refresh -eq 1 ]]; then
    mkdir -p "$CACHE_DIR"
    local tmp
    tmp=$(mktemp)

    echo "⬇  Téléchargement Lexique 4.00…" >&2
    if ! curl -fsSL --max-time 30 "$LEXIQUE_URL" -o "$tmp" \
       || [[ $(wc -l < "$tmp") -lt 1000 ]]; then
      echo "Erreur : téléchargement échoué." >&2
      rm -f "$tmp"
      [[ -f "$CACHE_FILE" ]] && echo "(cache existant conservé)" >&2 || exit 1
      return
    fi

    awk -F'\t' 'NR>1 {
      mot=$1; cgram=$5; freq=$10
      gsub(/\r/, "", mot)
      gsub(/\r/, "", cgram)
      if (length(mot)<4 || length(mot)>9) next
      if (mot !~ /^[a-z]+$/)  next
      if (mot ~ /[aqwzm]/)    next
      if (cgram !~ /^(NOM|VER|ADJ|ADV)$/) next
      if (freq+0 < 0.5) next
      print mot
    }' "$tmp" | sort -u > "$CACHE_FILE"

    rm -f "$tmp"

    local nb
    nb=$(wc -l < "$CACHE_FILE")
    echo "✓  Dictionnaire prêt : $nb mots (Lexique 4.00, sans a/q/w/z/m)." >&2
  fi
}

charger_dico

mapfile -t MOTS < "$CACHE_FILE"
nb=${#MOTS[@]}
[[ $nb -eq 0 ]] && { echo "Dictionnaire vide — relance avec -r." >&2; exit 1; }

generer() {
  local parts=()
  for (( i=0; i<NBMOTS; i++ )); do
    local mot="${MOTS[RANDOM % nb]}"
    [[ $MAJUSCULE -eq 1 ]] && mot="${mot^}"
    parts+=("$mot")
  done
  if [[ $CHIFFRE -eq 1 ]]; then
    local num=$(( RANDOM % 90 + 10 ))
    local pos=$(( RANDOM % ${#parts[@]} ))
    parts[$pos]="${parts[$pos]}${num}"
  fi
  local IFS="$SEP"
  echo "${parts[*]}"
}

MAX_TENTATIVES=200
tentative=0
while true; do
  phrase=$(generer)
  len=${#phrase}
  (( tentative++ ))
  if [[ $len -le $MAXLEN ]]; then
    echo "$phrase"
    printf "  ↳ %d/%d chars   %d mots dispo\n" "$len" "$MAXLEN" "$nb" >&2
    exit 0
  fi
  if [[ $tentative -ge $MAX_TENTATIVES ]]; then
    echo "Impossible de tenir ≤${MAXLEN} chars après $MAX_TENTATIVES essais." >&2
    exit 1
  fi
done
