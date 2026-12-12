# SNCFWifi

[![Build](https://github.com/antvgr/sncfwifi-macwidget/actions/workflows/build.yml/badge.svg)](https://github.com/antvgr/sncfwifi-macwidget/actions/workflows/build.yml)
[![GitHub Release](https://img.shields.io/github/v/release/antvgr/sncfwifi-macwidget?include_prereleases)](https://github.com/antvgr/sncfwifi-macwidget/releases/latest)
[![Coding with AI](https://img.shields.io/badge/Coding_with-AI-blue?style=flat)](https://github.com/nuclearrockstone/coding-with-ai-badge)

Un widget pour la barre de menus macOS qui affiche en temps réel les informations de votre
trajet : prochain arrêt, retard, vitesse, qualité du WiFi, données consommées. Il lit l'API locale
du portail WiFi embarqué, en lecture seule, sans authentification ni compte.

<p align="center">
  <img src="img/sncf-panel.gif" width="55%" alt="Le panneau du widget à bord d'un TGV INOUI" />
</p>

## Fonctionnalités

- **Pastille dans la barre de menus** : prochain arrêt et temps restant, avec une jauge de
  progression (`Berlin · 3h18`), ou `En gare de Lyon` à l'arrêt. Un retard s'y affiche par
  intermittence (`⚠ +12min · Régulation du trafic`).
- **Panneau détaillé** : numéro de train, destination, vitesse, desserte complète avec les horaires
  théoriques barrés en cas de retard, puis les informations propres au réseau (voie, position,
  connectivité, données…).
- **Notifications** : 5, 10 ou 15 minutes avant l'arrivée à la gare de votre choix ou au prochain
  arrêt, et en cas de changement de voie.
- **Carte du bar-restaurant** quand le réseau la publie.
- **Détection automatique du réseau** et actualisation toutes les 30 secondes.

Ce que le widget affiche dépend de ce que chaque portail embarqué expose : voir le
[tableau des réseaux](#réseaux-pris-en-charge).

## Installation

Prérequis : macOS 11 (Big Sur) ou plus récent, Apple Silicon ou Intel.

### Depuis la release GitHub

1. Téléchargez `SNCFWifi.zip` depuis la
   [dernière release](https://github.com/antvgr/sncfwifi-macwidget/releases/latest).
2. Décompressez l'archive et glissez `SNCFWifi.app` dans le dossier `Applications`.
3. Lancez l'app : l'icône apparaît dans la barre de menus.

### Avec Homebrew

```bash
brew tap antvgr/sncfwifi https://github.com/antvgr/sncfwifi-macwidget
brew install --cask sncfwifi
```

Le cask suit la dernière release sans numéro de version : `brew upgrade` ne détecte pas les
nouveautés. Pour mettre à jour, utilisez `brew reinstall --cask sncfwifi`.

## Premier lancement

**Ouverture de l'app.** L'app est signée localement, sans certificat Apple Developer : macOS peut
la bloquer au premier lancement. Faites un clic droit sur `SNCFWifi.app` puis **Ouvrir**, ou
exécutez `xattr -dr com.apple.quarantine /Applications/SNCFWifi.app`.

**Autorisation Localisation.** macOS (14.4 et plus récent) n'autorise la lecture du nom du réseau
WiFi qu'aux apps ayant accès aux Services de localisation. Le widget demande cette autorisation
uniquement pour reconnaître le WiFi d'un train ; l'icône de l'app apparaît dans le Dock le temps
de la demande. Si vous la refusez, le widget fonctionne quand même : il interroge alors les
portails pris en charge à chaque actualisation pour savoir si vous êtes à bord, ce qui consomme
davantage de batterie.

**Notifications.** L'autorisation est demandée au premier lancement ; elle sert aux alertes
d'arrivée et de changement de voie, réglables depuis l'icône d'engrenage du panneau.

**Lancement au démarrage.** Ajoutez `SNCFWifi.app` dans
`Réglages Système > Général > Éléments de connexion`.

## Réseaux pris en charge

| Réseau | Trains ou avions | Ce qui est affiché |
|---|---|---|
| **WiFi SNCF** | TGV INOUI, Intercités | Desserte, retard et sa cause, ETA, vitesse, qualité WiFi, données consommées |
| **WiFi Eurostar** | Eurostar transmanche et continental (ex-Thalys) | Vitesse, position, altitude, cap, liens montants, opérateurs mobiles, données. Pas de desserte : l'API ne la fournit pas |
| **WIFIonICE** | ICE (Deutsche Bahn) | Desserte, retard, ETA, voie de chaque arrêt, vitesse, connectivité et sa prévision, carte du bar-restaurant |
| **WiFi TGV Lyria** | TGV Lyria (Paris ↔ Suisse) | Desserte, ETA, vitesse, altitude, qualité WiFi. Horaires théoriques : l'API ne publie pas de retard |
| **WiFi Nomad** | TER équipés Nomad Digital (REMI Express) | Données consommées ; desserte et ETA théoriques après saisie du numéro de train |
| **WiFi Air France** | Avions Air France équipés Starlink | Vol, départ et arrivée, retard, ETA, vitesse, position, altitude, cap |

Endpoints, unités et particularités de chaque portail : [docs/reseaux.md](docs/reseaux.md).

Deux précisions utiles à bord :

- **WiFi Nomad** : le portail n'annonce pas le train. Saisissez son numéro dans
  **Réglages → Numéro de train…** ; la desserte est alors récupérée sur
  [tchoo.net](https://tchoo.net), un service tiers auquel ce numéro est envoyé.
- **WiFi Eurostar** : sur certaines rames, le portail attendu n'est pas joignable et le widget
  reste « non connecté » (voir les [limites connues](docs/reseaux.md#limites-connues)).

## Détection du réseau

Le nom du réseau WiFi (SSID) est comparé à ceux des réseaux connus : s'il correspond, l'API du
réseau est appelée directement. Si le SSID est inconnu ou illisible, les portails pris en charge
sont sondés en parallèle, à raison d'un appel chacun, et le résultat est mémorisé pour ce SSID. Un
réseau où rien ne répond est écarté pendant 5 minutes ; le bouton **Actualiser** relance la
détection immédiatement. Le détail est décrit dans
[docs/reseaux.md](docs/reseaux.md#détection-du-réseau).

## Compiler depuis les sources

Il faut les Xcode Command Line Tools (`xcode-select --install`). Le projet n'utilise ni projet
Xcode ni gestionnaire de paquets : un script compile, empaquette et signe l'app.

```bash
./build.sh
open SNCFWifi.app
```

Pour essayer le widget sans être dans un train, un serveur local rejoue les API SNCF et Eurostar :
voir [docs/mode-demo.md](docs/mode-demo.md).

## Documentation

- [docs/reseaux.md](docs/reseaux.md) : endpoints, unités, particularités et limites de chaque
  réseau.
- [docs/compilation.md](docs/compilation.md) : compilation, signature, publication des releases,
  icône et logos.
- [docs/mode-demo.md](docs/mode-demo.md) : simuler un trajet avec le serveur local.
- [docs/ajouter-un-reseau.md](docs/ajouter-un-reseau.md) : prendre en charge un nouveau portail.

## Contribuer

Les contributions sont bienvenues, en particulier les relevés faits à bord
(**Debug → Copier le JSON** copie les réponses brutes du portail). Ajouter un réseau tient en un
fichier Swift : la marche à suivre est dans
[docs/ajouter-un-reseau.md](docs/ajouter-un-reseau.md).

## À propos

Ce projet est développé en grande partie avec l'aide d'une intelligence artificielle. Il n'est
affilié à aucune des compagnies citées, dont les noms et marques appartiennent à leurs
propriétaires.
