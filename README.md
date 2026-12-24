# Categorized ToDo — KDE Plasma 6 plasmoid

Un plasmoide (gadget de escritorio y de panel) para **Kubuntu 26.04**
(**KDE Plasma 6.6** + **Qt 6.10**) que implementa una lista de tareas con
categorías, prioridades, subtareas y archivo.

Todo el código es QML puro. **No se usan librerías externas**: sólo los módulos
que vienen con Plasma 6 y Qt 6 (`org.kde.plasma.*`, `org.kde.kirigami`,
`QtQuick`, `QtQuick.Controls`, `QtQuick.Dialogs`).

> **Plasma 5**: esta rama es el port a Plasma 6 (versión 2.0.0, mismo `Id` de
> plugin y mismas claves de configuración). La versión para Plasma 5.27 / Qt 5.15
> sigue en la rama `claude/todo-notion-jira-enhancements`.

---

## Modos

El plasmoide soporta varios modos (configurable en la pestaña *General*
del diálogo de configuración):

- **ToDo** (por defecto): la lista local con hasta **7 categorías**,
  prioridades, subtareas, archivado, export/import JSON, y una pestaña
  **Global** que muestra todas las tareas con la franja de color de su
  categoría. En la vista compacta del panel, **hover sobre cada cuadrado**
  muestra las tareas pendientes de esa categoría. Ahora además puede
  **sincronizarse de ida y vuelta con Notion** (API HTTP) — ver
  [`docs/NOTION.md`](docs/NOTION.md). Las tareas se **reordenan
  arrastrando** la manija ≡ de la izquierda, o con **Shift + arrastrar** desde
  cualquier parte de la tarjeta; mientras la movés, las demás se corren en vivo
  para hacerle lugar. El orden se guarda por categoría (Global mantiene su
  orden automático), y el botón de orden del encabezado (a la izquierda de
  expandir/colapsar) ordena la categoría de la más nueva a la más antigua y muestran **hace cuánto
  se crearon** (`Hace 5min`, `Hace 7h`, `Hace 25d`, `Hace 1m 7d`; la fecha
  exacta al pasar el mouse).
- **Jira**: vista de **solo lectura** de las incidencias asignadas a
  tu usuario en Jira Cloud, con hasta **10 categorías** configurables.
  Click en una incidencia abre un **modal de detalle** (tipo, prioridad,
  padre, asignado, tiempos, descripción y **comentarios**). El color de
  cada etiqueta de estado es configurable (pestaña *Estados Jira*).
  **Click derecho → «Pasar a TEST QA»** lleva la subtarea por cada estado de
  una ruta configurable. Las subtareas de una HU de tipo *Error* se resaltan en
  rojo tenue y las que mencionan *Sprint* (palabras y color configurables) en
  cian; cada tarjeta muestra cuándo se creó y hace cuánto. Las listas se
  **reordenan arrastrando** la manija ≡ o con **Shift + arrastrar** sobre la
  tarjeta (orden por pestaña, guardado en SQLite; lo nuevo aparece arriba); el
  botón a la izquierda de «Refrescar» ordena la pestaña de la más nueva a la más
  antigua.
  Detalles, JQL de ejemplo y notas de seguridad en
  [`docs/JIRA.md`](docs/JIRA.md).
- **GitHub Projects**: vista de **solo lectura** de los ítems de un
  proyecto V2 (Issues, Pull Requests y Draft Issues). Configurás un
  Personal Access Token + el owner + el número de proyecto. Cada
  categoría filtra por *Status*, *Type*, *State* o *Repo*. Detalles en
  [`docs/GH_PROJECTS.md`](docs/GH_PROJECTS.md).
- **Trello**: las tarjetas de **un tablero**, con **una pestaña por lista**
  (ocultables y con color propio). Por defecto solo tus tarjetas. Podés
  **crear** (rápida o con modal), **editar** (título, descripción, lista,
  etiquetas, miembros, vencimiento), **mover** entre listas (click derecho),
  manejar **checklists** y **comentarios**. Click central abre la tarjeta en
  trello.com. Detalles en [`docs/TRELLO.md`](docs/TRELLO.md).

> El modo **Notion por CLI** (`ntn`) quedó **deshabilitado momentáneamente**;
> Notion ahora se integra como sincronización dentro del modo ToDo.

> Desde la **vista compacta** (panel), la **rueda del mouse** cambia de
> modo: ToDo → Jira 1 → Jira 2 → GitHub Projects → Trello → ToDo. **Click en
> un cuadrado de color** abre el popup (en Jira y Trello, directamente en esa
> categoría / lista); al pasar el mouse por encima se ven los títulos.

---

## Características

### Vista completa (popup)

- **Pestañas por categoría** (hasta 4, configurable de 1 a 4). Cada pestaña
  tiene el color de la categoría, su nombre y un contador de tareas pendientes.
- **Alta rápida** de tareas por categoría (título + prioridad).
- **Botón “Nueva…”** para el diálogo completo con descripción, categoría
  y prioridad.
- Cada tarea muestra:
  - Casilla para marcarla como hecha.
  - Título (con tachado si está hecha).
  - Franja de color de la categoría a la izquierda.
  - Chip de prioridad **XS / S / M / L / XL** (coloreado según nivel).
  - Botón para **expandir** (ver descripción y subtareas).
  - Botón **Editar** (título, descripción, categoría, prioridad).
  - Botón **Archivar** (la manda al módulo de archivado; sólo ahí se
    puede borrar).
- **Subtareas** dentro de cada tarea: cada una con su propia casilla,
  prioridad, botón para editar y botón para eliminar. También una fila inline
  de “Agregar subtarea”.
- **Exportar / Importar JSON por categoría**:
  - Botón **Exportar** (icono de exportación) en la cabecera de cada
    pestaña: abre un diálogo con todo el JSON de esa categoría
    (incluyendo subtareas) listo para copiar al portapapeles.
  - Botón **Importar** (icono de importación) en la cabecera de cada
    pestaña: abre un diálogo donde se pega un JSON y se agregan las
    tareas a esa categoría. Soporta tanto el formato exportado
    (`{ schema, tasks: [...] }`) como un array plano de tareas.
- Pestaña **Archivo**:
  - Muestra las tareas archivadas con fecha y la categoría original.
  - Botón para **restaurar** a la lista activa.
  - Botón para **borrar permanentemente** (con confirmación opcional).
  - Botón para **vaciar archivo**.

### Vista compacta (panel / systray)

Diseñada para ir en una barra de tareas. Muestra, **en horizontal**, una
casilla con el color de cada categoría seguida del número de tareas
pendientes de esa categoría. Por ejemplo:

```
[verde] 1   [amarillo] 3   [azul] 5   [rojo] 0
```

Opciones (pestaña *Apariencia* de la configuración):
- **Disposición del contador**: a la derecha del cuadrado (predeterminado)
  o **dentro** del cuadrado (en ese caso el cuadrado es más grande y el
  número se centra dentro).
- **Color del número por categoría**: blanco o negro, elegido
  individualmente para que contraste con cada color de categoría.
- Mostrar u ocultar el nombre al lado del contador.
- Ocultar las categorías con 0 pendientes.

Clic abre el popup.

### Configuración (todo configurable)

Pestaña **General**:
- Cantidad de categorías activas (1 – 4).
- Mostrar / ocultar las insignias de prioridad.
- Confirmar antes de borrar permanentemente.
- Tamaño del popup (alto y ancho).

Pestaña **Categorías**:
- Nombre y color de las 4 ranuras de categoría (las que excedan la cantidad
  activa simplemente no se muestran; los datos no se pierden).
- Selector de color nativo Qt (`QtQuick.Dialogs.ColorDialog`).

Pestaña **Apariencia** (controla la vista compacta):
- Disposición del contador: a la derecha o dentro del cuadrado.
- Color del número (blanco / negro) por categoría con vista previa.
- Mostrar nombre al lado de cada contador.
- Mostrar categorías con cero pendientes.

---

## Instalación

Requisitos: Kubuntu 26.04 con Plasma 6 y Qt 6 (vienen por defecto).

### Dependencias QML

El plasmoide depende de cuatro módulos QML de Qt 6 que **a veces no se instalan
con Plasma por defecto**:

| Módulo QML                 | Paquete (Debian/Ubuntu)              |
| -------------------------- | ------------------------------------ |
| `QtQuick.LocalStorage`     | `qml6-module-qtquick-localstorage`   |
| `QtQuick.Controls`         | `qml6-module-qtquick-controls`       |
| `QtQuick.Dialogs`          | `qml6-module-qtquick-dialogs`        |
| `QtQuick.Layouts`          | `qml6-module-qtquick-layouts`        |

El `install.sh` los detecta automáticamente y ofrece instalarlos vía
`sudo apt install`. Si preferís hacerlo a mano:

```bash
sudo apt install qml6-module-qtquick-localstorage \
                 qml6-module-qtquick-controls \
                 qml6-module-qtquick-dialogs \
                 qml6-module-qtquick-layouts
```

En Fedora: `sudo dnf install qt6-qtdeclarative`
En Arch: `sudo pacman -S qt6-declarative`

> **Nota**: si al cargar el plasmoide ves el error
> `module "QtQuick.LocalStorage" is not installed`, instalá el paquete
> de arriba y reiniciá plasmashell con
> `systemctl --user restart plasma-plasmashell`.

### Instalar el plasmoide

```bash
# Desde el clon del repo
./install.sh            # instala para el usuario actual (chequea deps)
./install.sh --dev      # en su lugar, hace un symlink (modo desarrollo)
./install.sh --no-deps  # salta el chequeo de dependencias
./install.sh --uninstall
```

El script usa `kpackagetool6`, que ya viene con la sesión Plasma 6.

O a mano, sin el script:

```bash
kpackagetool6 -t Plasma/Applet -i package   # primera instalación
kpackagetool6 -t Plasma/Applet -u package   # actualizar (conserva la configuración)
```

Como el `Id` del plugin no cambió, al actualizar desde la versión de Plasma 5 el
widget conserva su configuración.

Una vez instalado, agrega el widget con:

1. Clic derecho en el escritorio o en el panel → **Agregar widgets…**.
2. Buscá **“ToDo”** o **“Categorized ToDo”**.
3. Arrastralo al escritorio (vista completa) o al panel (vista compacta).

Si el widget no aparece en el buscador, reiniciá Plasma:
```bash
systemctl --user restart plasma-plasmashell
```

---

## Estructura del paquete

```
package/
├── metadata.json                 # metadatos del plasmoide (id, autor, …)
├── contents/
│   ├── config/
│   │   ├── main.xml              # esquema KCfg: opciones + datos serializados
│   │   └── config.qml            # define las pestañas del diálogo de config
│   └── ui/
│       ├── main.qml              # root: dispatcher por modo
│       ├── CompactRepresentation.qml   # vista para el panel (todo + jira)
│       ├── FullRepresentation.qml      # popup dispatcher por modo
│       ├── TodoView.qml          # popup contents en modo ToDo
│       ├── JiraView.qml          # popup contents en modo Jira
│       ├── JiraIssueItem.qml     # delegate de una incidencia
│       ├── SwatchBadge.qml       # entrada del panel reusable
│       ├── CategoryView.qml      # lista de tareas de una categoría
│       ├── ArchiveView.qml       # lista de archivadas
│       ├── TaskItem.qml          # delegate de una tarea (con subtareas)
│       ├── PriorityBadge.qml     # chip XS/S/M/L/XL
│       ├── PrioritySelector.qml  # combo XS/S/M/L/XL
│       ├── TabCountBadge.qml     # contador circular dentro de las pestañas
│       ├── TaskEditDialog.qml    # diálogo nuevo/editar tarea
│       ├── SubtaskEditDialog.qml # diálogo editar subtarea
│       ├── ExportDialog.qml      # diálogo de exportación JSON por categoría
│       ├── ImportDialog.qml      # diálogo de importación JSON por categoría
│       ├── CategoryHelper.qml    # helper: lee nombres/colores desde config
│       ├── Database.qml          # wrapper SQLite (QtQuick.LocalStorage)
│       ├── TaskStore.qml         # modelo en memoria + persistencia (SQLite)
│       ├── JiraStore.qml         # cliente REST de Jira + cache (SQLite)
│       ├── configGeneral.qml     # pestaña General + selector de modo
│       ├── configCategories.qml  # pestaña Categorías ToDo
│       ├── configAppearance.qml  # pestaña Apariencia
│       ├── configJira.qml        # pestaña Jira (sitio, email, token, JQL)
│       ├── configJiraCategories.qml # pestaña Categorías Jira (filtros + colores)
│       ├── GhStore.qml           # cliente GraphQL de GitHub Projects + cache
│       ├── GhView.qml            # popup contents en modo GitHub Projects
│       ├── GhItemDelegate.qml    # delegate de un ítem (Issue / PR / Draft)
│       ├── configGh.qml          # pestaña GitHub (token, owner, project #)
│       ├── configGhCategories.qml # pestaña Categorías GH (filtros + colores)
│       ├── TrelloStore.qml       # cliente REST de Trello (lectura + escritura) + cache
│       ├── TrelloView.qml        # popup contents en modo Trello (una pestaña por lista)
│       ├── TrelloCardItem.qml    # delegate de una tarjeta
│       ├── TrelloCardDialog.qml  # modal de detalle / edición / creación
│       ├── configTrello.qml      # pestaña Trello (key, token, tablero)
│       └── configTrelloLists.qml # pestaña Listas Trello (mostrar/ocultar + colores)
├── install.sh
├── docs/
│   ├── PERSISTENCE.md            # cómo persiste el modo ToDo
│   ├── JIRA.md                   # cómo configurar el modo Jira
│   ├── GH_PROJECTS.md            # cómo configurar el modo GitHub Projects
│   └── TRELLO.md                 # cómo configurar el modo Trello
└── README.md
```

---

## Modelo de datos

Las tareas, subtareas, cache de Jira y credenciales de Jira se guardan
en una base **SQLite** vía `QtQuick.LocalStorage` (incluido en
Qt 6, no es una librería externa). El archivo `.sqlite` vive bajo
`~/.local/share/KDE/plasmashell/QML/OfflineStorage/Databases/`. Cada
mutación es una transacción atómica con `fsync()`, así que sobrevive a
reinicios y crashes de plasmashell.

La configuración del widget (modo, categorías, colores, opciones del
panel) sigue en `Plasmoid.configuration`. Las **credenciales de Jira**
se persisten en los dos lados a la vez: si Plasma las pierde, el
plasmoide las recupera del SQLite en el siguiente arranque. Los
detalles —esquema, ubicación exacta, backup, debugging— están en
[`docs/PERSISTENCE.md`](docs/PERSISTENCE.md).

Forma de cada tarea:

```json
{
    "id": 12,
    "title": "Comprar pan",
    "description": "Panadería de la esquina",
    "category": 0,
    "priority": "M",
    "done": false,
    "createdAt": 1730000000000,
    "archivedAt": 0,
    "subtasks": [
        { "id": 13, "title": "Pedir integral", "priority": "S", "done": false }
    ]
}
```

Dos arrays independientes: `tasksJson` (activas) y `archivedJson`
(archivadas). Cuando se **archiva** una tarea se mueve de uno a otro; cuando
se **restaura** se hace el movimiento inverso; cuando se **borra permanentemente**
se remueve del archivo. De esta forma, **una tarea sólo puede eliminarse
desde el archivo**, que es lo que pedimos.

---

## Flujo de uso

1. Crear una tarea: escribí el título en el campo superior de una pestaña y
   Enter, o clic en **“Nueva…”** para abrir el diálogo con descripción.
2. Expandí la tarea (botón ▼) para agregar subtareas y verlas.
3. Marcá la tarea (o subtarea) como completada con la casilla.
4. Cuando termines la tarea, clic en el botón de **archivar** (icono de caja).
   La tarea deja de aparecer en la pestaña de su categoría y pasa a
   **Archivo**.
5. Desde la pestaña **Archivo** podés:
   - Restaurarla a la lista activa.
   - Eliminarla permanentemente.
6. La vista compacta del panel refleja en tiempo real cuántas tareas
   pendientes hay por categoría.

---

## Desarrollo

Para iterar sin desinstalar/reinstalar cada vez:

```bash
./install.sh --dev            # hace un symlink al paquete
systemctl --user restart plasma-plasmashell
```

A partir de ahí cualquier cambio en `package/contents/ui/*.qml` se aplica
al recargar el plasmoide (o reiniciar plasmashell).

Logs de errores QML:
```bash
journalctl --user -f | grep -iE "qml|plasma"
# o bien:
plasmashell --replace 2>&1 | grep -i -E 'qml|warning|error'

# Prueba aislada del paquete (paquete plasma-sdk):
plasmoidviewer -a package
```

---

## Licencia

MIT. Ver `metadata.json`.
