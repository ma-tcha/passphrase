#!/usr/bin/env bash
# passphrase.sh — phrases de passe FR, ASCII pur, keymap-agnostic, ≤38 chars
# Lettres bannies : a q w z m  (positions AZERTY↔QWERTY↔QWERTZ différentes)
# Source : Lexique 4.00 — Boris New & Christophe Pallier (lexique.org)
#
# Colonnes Lexique 4.00 :
#   $1  = 1_Mot      $5  = 5_Cgram      $10 = 10_FreqMot (occ/million, décimal)

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/passphrase_fr"
CACHE_TTL=$((30 * 24 * 3600))
LEXIQUE_URL="http://www.lexique.org/databases/Lexique400/Lexique400.tsv"
WIKT_API="https://fr.wiktionary.org/w/api.php"
WIKT_USER_AGENT="passphrase.sh/1.0 (https://fr.wiktionary.org)"
USER_THEMES_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/passphrase_fr/themes"
REPO_THEMES_DIR="$SCRIPT_DIR/themes"
THEMES_CACHE_DIR="$CACHE_DIR/themes"
THEMES_INDEX="$CACHE_DIR/themes_index.tsv"

NBMOTS=4
SEP="-"
MAJUSCULE=1
CHIFFRE=1
MAXLEN=38
FORCE_REFRESH=0
ALLOW_ALL=0
THEME=""
MIXTE=0
LIST_THEMES=0

usage() {
  cat <<EOF
Usage: $(basename "$0") [OPTIONS]

  -n N      Nombre de mots  (défaut: $NBMOTS, min: 2, max: 10)
  -s SEP    Séparateur      (défaut: "$SEP")
  -t THEME  Utiliser une thématique (voir -l)
  -x        Mode mixte : combine la thématique (-t) avec le dictionnaire général
  -l        Lister les thématiques disponibles
  -a        Autoriser toutes les lettres (y compris a q w z m)
  -m        Pas de majuscule
  -c        Pas de chiffre
  -r        Forcer le rechargement du dictionnaire
  -h        Aide

Lettres exclues par défaut : a q w z m  (positions différentes selon le keymap)
Longueur max              : ${MAXLEN} caractères
Source         : Lexique 4.00 (lexique.org) & Wiktionnaire (fr.wiktionary.org)
EOF
  exit 0
}

while getopts "n:s:t:xlamcrh" opt; do
  case $opt in
    n) NBMOTS=$OPTARG ;;
    s) SEP=$OPTARG ;;
    t) THEME=$OPTARG ;;
    x) MIXTE=1 ;;
    l) LIST_THEMES=1 ;;
    a) ALLOW_ALL=1 ;;
    m) MAJUSCULE=0 ;;
    c) CHIFFRE=0 ;;
    r) FORCE_REFRESH=1 ;;
    h) usage ;;
    *) usage ;;
  esac
done

if [[ $ALLOW_ALL -eq 1 ]]; then
  CACHE_FILE="$CACHE_DIR/mots_tous.txt"
else
  CACHE_FILE="$CACHE_DIR/mots.txt"
fi

[[ $NBMOTS -lt 2 ]] && NBMOTS=2
[[ $NBMOTS -gt 10 ]] && NBMOTS=10

cache_perime() {
  local fichier="$1"
  [[ $FORCE_REFRESH -eq 1 ]] && return 0
  [[ ! -f "$fichier" ]] && return 0
  local maintenant mtime
  maintenant=$(date +%s)
  mtime=$(stat -c %Y "$fichier" 2>/dev/null || stat -f %m "$fichier" 2>/dev/null)
  (( maintenant - mtime > CACHE_TTL ))
}

charger_dico() {
  if cache_perime "$CACHE_FILE"; then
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

    awk -F'\t' -v allow_all="$ALLOW_ALL" 'NR>1 {
      mot=$1; cgram=$5; freq=$10
      gsub(/\r/, "", mot)
      gsub(/\r/, "", cgram)
      if (length(mot)<4 || length(mot)>9) next
      if (mot !~ /^[a-z]+$/)  next
      if (!allow_all && mot ~ /[aqwzm]/) next
      if (cgram !~ /^(NOM|VER|ADJ|ADV)$/) next
      if (freq+0 < 0.5) next
      print mot
    }' "$tmp" | sort -u > "$CACHE_FILE"

    rm -f "$tmp"

    local nb
    nb=$(wc -l < "$CACHE_FILE")
    if [[ $ALLOW_ALL -eq 1 ]]; then
      echo "✓  Dictionnaire prêt : $nb mots (Lexique 4.00, toutes lettres)." >&2
    else
      echo "✓  Dictionnaire prêt : $nb mots (Lexique 4.00, sans a/q/w/z/m)." >&2
    fi
  fi
}

normaliser_ascii() {
  awk '{
    s = tolower($0)
    gsub(/[àâä]/, "a", s)
    gsub(/[éèêë]/, "e", s)
    gsub(/[îï]/, "i", s)
    gsub(/[ôö]/, "o", s)
    gsub(/[ùûü]/, "u", s)
    gsub(/ç/, "c", s)
    gsub(/œ/, "oe", s)
    gsub(/æ/, "ae", s)
    print s
  }'
}

wikt_requete() {
  local cmtitle="$1"
  local cmtype="$2"
  local cmcontinue="$3"
  local args=(
    -fsSL --max-time 15 -A "$WIKT_USER_AGENT" -G "$WIKT_API"
    --data-urlencode "action=query"
    --data-urlencode "list=categorymembers"
    --data-urlencode "cmtitle=$cmtitle"
    --data-urlencode "cmtype=$cmtype"
    --data-urlencode "cmlimit=500"
    --data-urlencode "format=xml"
  )
  [[ -n "$cmcontinue" ]] && args+=(--data-urlencode "cmcontinue=$cmcontinue")
  curl "${args[@]}"
}

charger_index_themes() {
  if cache_perime "$THEMES_INDEX"; then
    mkdir -p "$CACHE_DIR"
    local tmp_cats tmp_xml cont page=0
    tmp_cats=$(mktemp)
    tmp_xml=$(mktemp)
    cont=""

    echo "⬇  Téléchargement de la liste des thématiques (Wiktionnaire)…" >&2
    while (( page < 10 )); do
      if ! wikt_requete "Catégorie:Lexiques en français" "subcat" "$cont" > "$tmp_xml"; then
        rm -f "$tmp_cats" "$tmp_xml"
        if [[ -f "$THEMES_INDEX" ]]; then
          echo "(index des thématiques en cache conservé)" >&2
          return 0
        fi
        echo "Erreur : impossible de récupérer les thématiques en ligne." >&2
        return 1
      fi
      grep -o '<cm [^>]*>' "$tmp_xml" | sed -n 's/.*title="\([^"]*\)".*/\1/p' >> "$tmp_cats"
      cont=$(sed -n 's/.*cmcontinue="\([^"]*\)".*/\1/p' "$tmp_xml" | head -n 1)
      [[ -z "$cont" ]] && break
      (( page++ ))
    done
    rm -f "$tmp_xml"

    awk '
      function norm(str, s) {
        s = tolower(str)
        gsub(/[àâä]/, "a", s)
        gsub(/[éèêë]/, "e", s)
        gsub(/[îï]/, "i", s)
        gsub(/[ôö]/, "o", s)
        gsub(/[ùûü]/, "u", s)
        gsub(/ç/, "c", s)
        gsub(/œ/, "oe", s)
        gsub(/æ/, "ae", s)
        return s
      }
      /^Catégorie:Lexique en français / {
        cat = $0
        slug = cat
        sub(/^Catégorie:Lexique en français /, "", slug)
        sub(/^(de la |de l\x27|de l’|du |des |de |d\x27|d’)/, "", slug)
        slug = norm(slug)
        gsub(/[^a-z0-9]+/, "-", slug)
        gsub(/^-|-$/, "", slug)
        if (slug != "") print slug "\t" cat
      }
    ' "$tmp_cats" | sort -u -t$'\t' -k1,1 > "$THEMES_INDEX"
    rm -f "$tmp_cats"
  fi
}

lister_themes() {
  local trouves=()
  local dir f nom
  for dir in "$USER_THEMES_DIR" "$REPO_THEMES_DIR"; do
    [[ -d "$dir" ]] || continue
    for f in "$dir"/*.txt; do
      [[ -f "$f" ]] || continue
      nom=$(basename "$f" .txt)
      trouves+=("$nom (local)")
    done
  done

  if charger_index_themes && [[ -f "$THEMES_INDEX" ]]; then
    while IFS=$'\t' read -r slug _; do
      [[ -n "$slug" ]] && trouves+=("$slug")
    done < "$THEMES_INDEX"
  fi

  if [[ ${#trouves[@]} -eq 0 ]]; then
    echo "Aucune thématique trouvée." >&2
    exit 1
  fi
  printf '%s\n' "${trouves[@]}" | sort -u
  exit 0
}

telecharger_theme() {
  local nom="$1"
  charger_index_themes || exit 1

  local slug_recherche cat_titre slug_trouve
  slug_recherche=$(printf '%s\n' "$nom" | normaliser_ascii | tr -cs 'a-z0-9' '-' | sed 's/^-//;s/-$//')

  # Correspondance exacte d'abord, puis partielle
  IFS=$'\t' read -r slug_trouve cat_titre < <(awk -F'\t' -v s="$slug_recherche" '$1 == s { print $1 "\t" $2; exit }' "$THEMES_INDEX")
  if [[ -z "$cat_titre" ]]; then
    IFS=$'\t' read -r slug_trouve cat_titre < <(awk -F'\t' -v s="$slug_recherche" 'index($1, s) > 0 { print $1 "\t" $2; exit }' "$THEMES_INDEX")
  fi

  if [[ -z "$cat_titre" ]]; then
    echo "Erreur : thématique '$nom' introuvable (utilise -l pour lister)." >&2
    exit 1
  fi

  local cache_theme="$THEMES_CACHE_DIR/${slug_trouve}.txt"
  if cache_perime "$cache_theme"; then
    mkdir -p "$THEMES_CACHE_DIR"
    local tmp_mots tmp_xml cont page=0
    tmp_mots=$(mktemp)
    tmp_xml=$(mktemp)
    cont=""

    echo "⬇  Téléchargement de la thématique '$slug_trouve' ($cat_titre)…" >&2
    while (( page < 6 )); do
      if ! wikt_requete "$cat_titre" "page" "$cont" > "$tmp_xml"; then
        rm -f "$tmp_mots" "$tmp_xml"
        if [[ -f "$cache_theme" ]]; then
          echo "(cache existant conservé)" >&2
          echo "$cache_theme"
          return 0
        fi
        echo "Erreur : téléchargement de la thématique échoué." >&2
        exit 1
      fi
      grep -o '<cm [^>]*>' "$tmp_xml" | sed -n 's/.*title="\([^"]*\)".*/\1/p' >> "$tmp_mots"
      cont=$(sed -n 's/.*cmcontinue="\([^"]*\)".*/\1/p' "$tmp_xml" | head -n 1)
      [[ -z "$cont" ]] && break
      (( page++ ))
    done
    rm -f "$tmp_xml"

    normaliser_ascii < "$tmp_mots" | sort -u > "$cache_theme"
    rm -f "$tmp_mots"
  fi
  echo "$cache_theme"
}

trouver_theme() {
  local nom="$1"
  local dir
  for dir in "$USER_THEMES_DIR" "$REPO_THEMES_DIR"; do
    if [[ -f "$dir/${nom}.txt" ]]; then
      echo "$dir/${nom}.txt"
      return 0
    fi
  done
  telecharger_theme "$nom"
}

charger_theme() {
  local fichier="$1"
  mapfile -t THEME_MOTS < <(normaliser_ascii < "$fichier" | awk -v allow_all="$ALLOW_ALL" '{
    gsub(/\r/, "")
    sub(/#.*/, "")
    gsub(/^[ \t]+|[ \t]+$/, "")
    mot = $0
    if (length(mot) < 4 || length(mot) > 9) next
    if (mot !~ /^[a-z]+$/) next
    if (!allow_all && mot ~ /[aqwzm]/) next
    print mot
  }' | sort -u)

  if [[ ${#THEME_MOTS[@]} -eq 0 ]]; then
    echo "Erreur : aucun mot valide dans la thématique '$THEME'." >&2
    exit 1
  fi
}

[[ $LIST_THEMES -eq 1 ]] && lister_themes

if [[ -n "$THEME" ]]; then
  THEME_FILE=$(trouver_theme "$THEME")
  charger_theme "$THEME_FILE"
  if [[ $MIXTE -eq 1 ]]; then
    charger_dico
    mapfile -t MOTS < "$CACHE_FILE"
    nb=${#MOTS[@]}
    [[ $nb -eq 0 ]] && { echo "Dictionnaire vide — relance avec -r." >&2; exit 1; }
  fi
else
  charger_dico
  mapfile -t MOTS < "$CACHE_FILE"
  nb=${#MOTS[@]}
  [[ $nb -eq 0 ]] && { echo "Dictionnaire vide — relance avec -r." >&2; exit 1; }
fi

generer() {
  local parts=()
  local i mot
  if [[ -n "$THEME" && $MIXTE -eq 0 ]]; then
    local nbt=${#THEME_MOTS[@]}
    for (( i=0; i<NBMOTS; i++ )); do
      mot="${THEME_MOTS[RANDOM % nbt]}"
      [[ $MAJUSCULE -eq 1 ]] && mot="${mot^}"
      parts+=("$mot")
    done
  elif [[ -n "$THEME" && $MIXTE -eq 1 ]]; then
    local nbt=${#THEME_MOTS[@]}
    local nb_theme=$(( NBMOTS / 2 ))
    [[ $nb_theme -lt 1 ]] && nb_theme=1
    local nb_dico=$(( NBMOTS - nb_theme ))
    for (( i=0; i<nb_theme; i++ )); do
      mot="${THEME_MOTS[RANDOM % nbt]}"
      [[ $MAJUSCULE -eq 1 ]] && mot="${mot^}"
      parts+=("$mot")
    done
    for (( i=0; i<nb_dico; i++ )); do
      mot="${MOTS[RANDOM % nb]}"
      [[ $MAJUSCULE -eq 1 ]] && mot="${mot^}"
      parts+=("$mot")
    done
    # Mélange de Fisher-Yates pour ne pas placer le thème toujours en premier
    local j tmp
    for (( i=${#parts[@]}-1; i>0; i-- )); do
      j=$(( RANDOM % (i + 1) ))
      tmp="${parts[i]}"
      parts[i]="${parts[j]}"
      parts[j]="$tmp"
    done
  else
    for (( i=0; i<NBMOTS; i++ )); do
      mot="${MOTS[RANDOM % nb]}"
      [[ $MAJUSCULE -eq 1 ]] && mot="${mot^}"
      parts+=("$mot")
    done
  fi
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
    if [[ -n "$THEME" && $MIXTE -eq 0 ]]; then
      printf "  ↳ %d/%d chars   %d mots dispo (thème: %s)\n" "$len" "$MAXLEN" "${#THEME_MOTS[@]}" "$THEME" >&2
    elif [[ -n "$THEME" && $MIXTE -eq 1 ]]; then
      printf "  ↳ %d/%d chars   %d+%d mots dispo (thème mixte: %s)\n" "$len" "$MAXLEN" "${#THEME_MOTS[@]}" "$nb" "$THEME" >&2
    else
      printf "  ↳ %d/%d chars   %d mots dispo\n" "$len" "$MAXLEN" "$nb" >&2
    fi
    exit 0
  fi
  if [[ $tentative -ge $MAX_TENTATIVES ]]; then
    echo "Impossible de tenir ≤${MAXLEN} chars après $MAX_TENTATIVES essais." >&2
    exit 1
  fi
done
