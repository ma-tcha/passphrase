# passphrase.sh

Générateur de phrases de passe en français, **sans ambiguïté de clavier**.

Les lettres `a q w z m` sont exclues car elles changent de position selon le keymap (AZERTY / QWERTY / QWERTZ) — taper une phrase de passe à l'aveugle sur une machine avec un keymap différent reste donc sans risque.

Les mots sont tirés du **Lexique 4.00** (Boris New & Christophe Pallier — [lexique.org](http://www.lexique.org)), filtré sur les noms, verbes, adjectifs et adverbes fréquents (≥ 0.5 occ/million), en ASCII pur, 4 à 9 lettres.

## Exemple

```
Filet-Tordu47-Libre-Verni
  ↳ 25/38 chars   8412 mots dispo
```

## Installation

```bash
chmod +x passphrase.sh
# optionnel : rendre disponible globalement
sudo cp passphrase.sh /usr/local/bin/passphrase
```

Dépendances : `bash`, `curl`, `awk` (présents sur toute distro standard).

## Usage

```
./passphrase.sh [OPTIONS]

  -n N      Nombre de mots  (défaut: 4, min: 2, max: 10)
  -s SEP    Séparateur      (défaut: "-")
  -t THEME  Utiliser une thématique (voir -l)
  -x        Mode mixte : combine la thématique (-t) avec le dictionnaire général
  -l        Lister les thématiques disponibles
  -a        Autoriser toutes les lettres (y compris a q w z m)
  -m        Pas de majuscule
  -c        Pas de chiffre
  -r        Forcer le rechargement du dictionnaire
  -h        Aide
```

### Thématiques

Les thématiques peuvent venir :
1. **En ligne (Wiktionnaire)** : les centaines de catégories de `Catégorie:Lexiques en français` (`astronomie`, `musique`, `sport`, `jardinage`, etc.) sont téléchargées à la demande via l'API Wiktionnaire et mises en cache 30 jours dans `~/.cache/passphrase_fr/themes/` (renouvelable avec `-r`).
2. **Localement** : des listes sont fournies dans `themes/` (`chien`, `cuisine`, `espace`, `informatique`, `nature`), et vous pouvez en ajouter dans `themes/` ou `~/.config/passphrase_fr/themes/` (un mot par ligne, `#` pour les commentaires). Les fichiers locaux sont prioritaires sur les thématiques en ligne.

Les mots des thématiques sont automatiquement normalisés (accents retirés) et filtrés selon les mêmes règles (4 à 9 lettres ASCII, sans `a q w z m` sauf avec `-a`).

- **100 % thématique** : `./passphrase.sh -t astronomie` (ou `-t chien`).
- **Mode mixte** : `./passphrase.sh -t astronomie -x` (combine la thématique avec le dictionnaire général pour conserver une entropie élevée).

## Fonctionnement

1. Au premier lancement, le dictionnaire Lexique 4.00 est téléchargé et filtré, puis mis en cache dans `~/.cache/passphrase_fr/mots.txt`.
2. Le cache est renouvelé automatiquement tous les 30 jours (ou avec `-r`).
3. La phrase générée est rejetée et regénérée si elle dépasse 38 caractères (max 200 tentatives).

## Licence

Données linguistiques : [Lexique 4.00](http://www.lexique.org) — Boris New & Christophe Pallier.  
Script : domaine public.
