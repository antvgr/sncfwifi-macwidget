# Mode démo

Le mode démo permet de faire fonctionner le widget sans être à bord : un serveur local rejoue les
réponses des portails, et l'app l'interroge à la place du réseau réel.

Le serveur rejoue deux plateformes, servies en parallèle :

| Plateforme | Chemins servis | Format |
|---|---|---|
| WiFi SNCF | `/router/api/train/gps`, `/router/api/train/progress` (ou `/details`), `/router/api/bar/attendance`, `/router/api/connection/statistics`, `/router/api/connection/status` | JSON |
| WiFi Eurostar (Icomera) | `/api/jsonp/position/`, `/api/jsonp/user/`, `/api/jsonp/users/`, `/api/jsonp/connectivity/`, `/api/jsonp/system/` | JSONP |

Les autres réseaux (ICE, Lyria, Nomad, Air France) ne sont pas rejoués : ils ne se testent qu'à
bord.

## Utilisation

1. Lancez le serveur (Python 3, aucune dépendance) :

   ```bash
   ./start_demo_server.sh
   ```

   Il écoute sur `http://127.0.0.1:8787`.

2. Dans le widget, ouvrez le menu **Debug** (icône coccinelle du pied de page) et cochez
   **Mode Démo (serveur local)**.
3. Choisissez la plateforme interrogée dans **Debug → Réseau simulé** : `TGV INOUI` ou `Eurostar`.
   Le menu liste tous les réseaux, mais seuls ces deux-là sont rejoués par le serveur.
4. Ouvrez le panneau de contrôle avec **Debug → Ouvrir le panneau démo**, ou directement à
   l'adresse `http://127.0.0.1:8787`.

Si le serveur n'est pas lancé, le panneau du widget affiche « Serveur démo indisponible ».

## Panneau de contrôle

La page servie par le serveur modifie l'état simulé à la volée :

| Plateforme | Paramètres réglables |
|---|---|
| WiFi SNCF | Numéro de train, vitesse, statut (en mouvement ou en gare), index de la gare courante, minutes avant la prochaine gare et la gare finale, retard et sa cause, qualité WiFi, appareils connectés, données consommées et restantes, remise à zéro, file d'attente au bar |
| WiFi Eurostar | Nom de la rame, état de la liaison, vitesse, technologie et RSSI des liens, modems actifs, utilisateurs, données consommées, quota et débit maximal |

L'état est aussi lisible et modifiable par HTTP : `GET /api/state` renvoie l'état courant,
`POST /api/state` le met à jour.

## Fidélité de la simulation

Le serveur reproduit les conventions des API réelles, ce qui permet de vérifier la desserte, le
retard, la détection de l'arrêt en gare et les notifications :

- la vitesse SNCF est servie en m/s, comme à bord ;
- le champ `progress` d'un arrêt décrit le segment qui part de cet arrêt ;
- la position GPS suit l'état simulé : sur la gare à l'arrêt, entre deux gares sinon ;
- les réponses Icomera sont enveloppées en JSONP (`({ … });`), ce qui exerce aussi le
  décapsulage.

## Réglages associés

Le mode démo repose sur trois préférences du domaine `fr.sncf.wifi-widget` :

| Clé | Type | Rôle |
|---|---|---|
| `isDemoMode` | Booléen | Active le mode démo |
| `demoOperator` | Chaîne | Identifiant du réseau simulé (`sncf`, `eurostar`) |
| `demoServerBaseURL` | Chaîne | Adresse du serveur, `http://127.0.0.1:8787` par défaut |
