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

  -n N    Nombre de mots  (défaut: 4, min: 2, max: 10)
  -s SEP  Séparateur      (défaut: "-")
  -m      Pas de majuscule
  -c      Pas de chiffre
  -r      Forcer le rechargement du dictionnaire
  -h      Aide
```

## Fonctionnement

1. Au premier lancement, le dictionnaire Lexique 4.00 est téléchargé et filtré, puis mis en cache dans `~/.cache/passphrase_fr/mots.txt`.
2. Le cache est renouvelé automatiquement tous les 30 jours (ou avec `-r`).
3. La phrase générée est rejetée et regénérée si elle dépasse 38 caractères (max 200 tentatives).

## Licence

Données linguistiques : [Lexique 4.00](http://www.lexique.org) — Boris New & Christophe Pallier.  
Script : domaine public.
