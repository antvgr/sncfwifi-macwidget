# Compilation et publication

SNCFWifi est une application AppKit et SwiftUI compilée directement avec `swiftc`. Il n'y a ni
projet Xcode, ni `Package.swift`, ni dépendance externe.

## Prérequis

- macOS avec les Xcode Command Line Tools (`xcode-select --install`).
- Python 3, uniquement pour le [mode démo](mode-demo.md).

## Compiler

```bash
./build.sh
open SNCFWifi.app
```

`build.sh` enchaîne les étapes suivantes :

1. compilation des sources de `Sources/` pour `arm64` puis pour `x86_64`, avec macOS 11 comme
   cible minimale ;
2. fusion des deux binaires en un binaire universel (`lipo`) ;
3. assemblage du bundle `SNCFWifi.app` : `Info.plist`, icône, logos de `Resources/Logos/` ;
4. signature ad-hoc avec les droits de `Resources/entitlements.plist`.

Deux points à connaître :

- **La liste des sources est explicite.** Un nouveau fichier Swift doit être ajouté à
  `SWIFT_SOURCES` dans `build.sh`, sans quoi il n'est pas compilé.
- **La signature ad-hoc est indispensable.** Sans elle, macOS ne rattache pas l'autorisation
  Localisation à l'app et le nom du réseau WiFi reste illisible. Le script supprime les attributs
  étendus du bundle juste avant de signer et réessaie jusqu'à trois fois : dans un dossier
  synchronisé par iCloud Drive, ces attributs sont réappliqués en continu et font échouer
  `codesign`.

L'app est signée localement, sans certificat Apple Developer ni notarisation. Sur une autre
machine, macOS la bloque au premier lancement : voir la section « Premier lancement » du
[README](../README.md#premier-lancement).

## Structure du dépôt

| Chemin | Contenu |
|---|---|
| `Sources/` | Code Swift. `TrainProvider.swift` définit le contrat commun ; chaque réseau a son fichier `*DataSource.swift` |
| `Resources/` | `Info.plist`, droits de signature, icône, logos |
| `scripts/` | Serveur de démo, génération de l'icône, rédaction des notes de release |
| `Casks/sncfwifi.rb` | Cask Homebrew |
| `img/` | Captures d'écran de la documentation |
| `build.sh` | Compilation, empaquetage et signature |

## Releases

Le workflow `.github/workflows/build.yml` publie une release à chaque push sur `main` :

- le numéro de version reprend le dernier tag `vX.Y.Z` en incrémentant le correctif ;
- la version est inscrite dans `Info.plist` avant la compilation ;
- l'app est compilée par `build.sh`, puis archivée dans `SNCFWifi.zip` ;
- les notes de version sont produites par `scripts/release_notes.py`, qui regroupe les commits
  selon leur préfixe [Conventional Commits](https://www.conventionalcommits.org/fr/)
  (`feat:`, `fix:`, `docs:`…).

Pousser un tag `vX.Y.Z` publie exactement ce numéro.

Le cask Homebrew télécharge `releases/latest/download/SNCFWifi.zip` et ne porte pas de numéro de
version : il n'a pas à être modifié à chaque release, mais `brew upgrade` ne détecte pas les
nouvelles versions (`brew reinstall --cask sncfwifi` les installe).

## Icône de l'app

`Resources/AppIcon.icns` est versionné. Pour le régénérer :

```bash
./scripts/make_icon.sh
```

Le script rend un PNG de 1024 px avec `scripts/make_icon.swift`, puis produit les déclinaisons
avec `sips` et `iconutil`.

## Logos des compagnies

Quand un fichier `logo-<id>.png` est présent dans `Resources/Logos/`, l'en-tête du panneau
l'affiche à la place de l'icône générique et du nom de la compagnie. `<id>` est l'identifiant du
réseau (`sncf`, `eurostar`, `ice`, `lyria`, `nomad`, `airfrance`). Les variantes `@2x` et `-dark`
sont facultatives, et le PDF vectoriel est accepté.

Les logos étant des marques déposées, le dépôt n'embarque que celui de TGV Lyria ; pour les autres
réseaux, l'en-tête affiche l'icône générique et le nom. Les conventions de nommage et de format
sont détaillées dans [Resources/Logos/README.md](../Resources/Logos/README.md).
