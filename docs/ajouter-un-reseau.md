# Ajouter un réseau

Un réseau correspond à un fichier Swift. Les vues, le contrôleur et la pastille de la barre de
menus n'ont pas à être modifiés : ils s'adaptent à ce que le réseau déclare.

## Étapes

### 1. Créer la source de données

Créez `Sources/MonReseauDataSource.swift`, conforme au protocole `TrainDataSource` défini dans
[`Sources/TrainProvider.swift`](../Sources/TrainProvider.swift) :

```swift
final class MonReseauDataSource: TrainDataSource {

    let descriptor = TrainProviderDescriptor(
        id: "monreseau",
        displayName: "Mon Réseau",
        ssids: ["mon_wifi_train"],        // en minuscules
        accentHex: 0x1B7F4B,              // couleur d'accent du panneau
        features: [.speed, .position],    // pilote la forme du panneau
        apiHost: "portail.exemple",
        requiresPrivateAPIHost: true      // l'API n'est joignable qu'à bord
    )

    func probe(completion: @escaping (Bool) -> Void) {
        // Un seul appel : « suis-je à bord ? »
    }

    func fetch(completion: @escaping (TrainSnapshot?) -> Void) {
        // Appelez l'API, puis rendez un TrainSnapshot (nil si elle est injoignable).
    }
}
```

### 2. Enregistrer le réseau

Ajoutez une instance à `TrainProviders.all`, dans `Sources/TrainProvider.swift`. L'ordre ne sert
qu'à départager deux réseaux qui répondraient en même temps.

### 3. Ajouter le fichier à la compilation

Ajoutez le fichier à `SWIFT_SOURCES` dans `build.sh` : la liste est explicite.

### 4. Tester

```bash
./build.sh && open SNCFWifi.app
```

**Debug → Copier le JSON** copie les réponses brutes reçues du portail, ainsi que le diagnostic de
détection. Pour valider le décodage sans être à bord, compilez les sources avec un point d'entrée
de test à la place de `Sources/main.swift`, qui appelle votre source sur des réponses
enregistrées.

## Le descripteur

| Champ | Rôle |
|---|---|
| `id` | Identifiant interne, utilisé aussi pour le nom du logo (`logo-<id>.png`) |
| `displayName` | Nom affiché dans l'en-tête et la pastille |
| `ssids` | SSID reconnus, en minuscules. Peut être vide : le réseau est alors trouvé par la sonde |
| `accentHex` | Couleur d'accent du panneau |
| `features` | Ce que l'API sait fournir, voir ci-dessous |
| `apiHost` | Hôte de l'API |
| `requiresPrivateAPIHost` | N'accepter l'API que si `apiHost` résout vers une adresse privée. À activer dès que l'hôte est aussi joignable depuis Internet |
| `symbolName` | Pictogramme SF Symbols de l'en-tête en l'absence de logo (`tram.fill` par défaut) |

## Les fonctionnalités déclarées

| Valeur | Effet |
|---|---|
| `.journey` | Desserte, ETA, réglages et notifications d'arrivée |
| `.speed` | Le réseau fournit la vitesse |
| `.position` | Le réseau fournit la position |
| `.uplink` | Le réseau décrit ses liens montants |
| `.dataQuota` | Le réseau fournit un compteur de données |
| `.wifiQuality` | Le réseau fournit une qualité WiFi de 0 à 5 |
| `.onboardMenu` | Affiche l'icône couverts et le second écran du panneau ; implémentez `fetchMenu` |
| `.manualTrainNumber` | Ajoute **Numéro de train…** aux réglages, pour un portail qui n'annonce pas le train |

## Ce que rend `fetch`

Un `TrainSnapshot` regroupe :

- `viewState` (`TrainViewState`) : le contenu du panneau. Les informations propres au réseau
  passent par `metrics`, une liste de `MetricRow`
  (`MetricRow(id: "position", symbol: "location.fill", text: "…")`), sans vue à écrire.
- `badge` (`StatusBadge`) : le contenu de la pastille. Avec `progress: nil`, aucune jauge n'est
  dessinée.
- `rawPayloads` : les réponses brutes par endpoint, reprises par **Debug → Copier le JSON**.
- `journey` (`JourneyContext`) : à fournir avec `stops` pour obtenir la desserte, l'ETA et les
  notifications d'arrivée ; `nil` si le réseau n'a pas de desserte.

Pour afficher la voie dans la desserte, renseignez `StopRow.platform` et
`StopRow.scheduledPlatform` : un écart entre les deux est signalé dans la desserte et, pour la
gare d'arrivée choisie, par une notification.

## Points d'attention

- **Validez le contenu, pas le code HTTP.** Plusieurs portails renvoient 200 avec une page HTML
  pour un chemin inconnu.
- **Vérifiez l'unité de la vitesse.** Elle est en m/s sur la plupart des portails, en km/h sur
  celui des ICE.
- **La sonde doit rester légère** : un seul appel, sur l'endpoint le plus petit.
- **Les sources vivent dans `TrainProviders.all`.** Une source créée à la volée est libérée avant
  le retour de son appel réseau et ne rend jamais rien.
- **Chargez à la demande ce qui est lourd.** `fetchMenu` n'est appelé qu'à l'ouverture de l'écran
  restaurant, pas à chaque actualisation.

Les relevés des réseaux existants, dans [reseaux.md](reseaux.md), donnent des exemples de ces
cas. Pour ajouter le logo de la compagnie, voir
[compilation.md](compilation.md#logos-des-compagnies).
