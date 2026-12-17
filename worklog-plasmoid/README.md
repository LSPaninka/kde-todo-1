# Jira / Clockify Worklog Calendar — KDE Plasma 6 plasmoid

Plasmoide independiente que muestra **una vista semanal** (Domingo a Sábado)
con los **worklogs** del usuario, permitiendo trabajar con tres fuentes
intercambiables:

- **Jira** (default): worklogs vía la REST API v3.
- **Clockify**: time entries vía la API v1 con `X-Api-Key`.
- **Jira / Clockify** (combinado): cada día se parte en dos columnas
  verticales — Jira a la izquierda (lila) y Clockify a la derecha
  (verde claro / color del proyecto en modo Clockify puro). Útil para
  ver dónde te falta cargar y para mirror Jira → Clockify con un click.

Permite **arrastrar sobre el grid** para crear una entrada y abre el modal
correspondiente (Jira: issue picker + comment; Clockify: project + tags +
billable + description). Las credenciales de Jira se comparten con el
plasmoide *Categorized ToDo* (mismo `categorizedtodorc`).

Compatible con Kubuntu 26.04 / Plasma 6.6 / Qt 6.10. QML puro, sin
librerías nativas. Necesita los módulos QML de Qt 6 `QtQuick.Controls` y
`QtQuick.Layouts` (paquetes `qml6-module-qtquick-controls` y
`qml6-module-qtquick-layouts` en Debian/Ubuntu).

> Esta rama es el port a Plasma 6 (versión 1.0.0, mismo `Id` de plugin y mismas
> claves de configuración). La versión para Plasma 5 sigue en la rama
> `claude/github-projects-integration-7Nm8D`.

---

## Modos

Cambiá entre fuentes desde el menú **hamburguesa** del footer (a la
izquierda de **Configurar…**):

| Modo | Qué muestra |
|---|---|
| **Jira** | Solo worklogs de Jira en la columna del día (full width). |
| **Jira / Clockify** | Día partido al medio: Jira (lila) a la izquierda, Clockify (verde claro) a la derecha. Aparece un botón extra **"Jira → Clockify"** en el footer para copiar worklogs de Jira como entradas Clockify con `description = CP-XXX: título`. |
| **Clockify** | Solo entradas Clockify, full width, coloreadas con el color del proyecto (si el proyecto tiene uno en Clockify). |

El **botón pin** en la esquina superior derecha del header mantiene el
popup abierto hasta que se vuelva a tocar (toggle de
`plasmoid.hideOnWindowDeactivate`).

---

## Vista compacta (panel)

Once vistas; se eligen en *General → Vista del panel* o girando la **rueda
del mouse** sobre el widget (las recorre en el orden de la tabla y vuelve a
empezar). Clic abre el popup.

| Vista | Qué muestra |
|---|---|
| **Hoy** (default) | Horas cargadas hoy (`5h30`) y una barra contra el *objetivo diario*, con la escala del heatmap (rojo → amarillo a la mitad → verde al 100%). |
| **Semana** | Cinco mini-barras, **lunes a viernes**: altura = horas / objetivo, mismo color; hoy subrayado, días futuros atenuados. |
| **Anillos separados** | Mini anillos **Sprint** (% de tiempo transcurrido) y **Horas** (% cargado), con los mismos colores y parpadeo que los del popup. |
| **Barra con marcador** | Una barra = horas cargadas; una línea vertical marca el % de tiempo del sprint (dónde *deberías* estar). Verde si vas al día, amarillo si vas un poco atrás, rojo si vas 15 puntos o más atrás. |
| **Barras apiladas** | Tiempo del sprint arriba, horas abajo, en la misma escala. Opción: **% adentro de cada barra** (legible sobre la parte llena y la vacía). |
| **Anillos concéntricos** | Un solo círculo: anillo exterior = tiempo, interior = horas. |
| **Anillo con marca** | Un anillo = horas (color según el ritmo) con una marca en el % de tiempo. |
| **Termómetros** | Dos barras verticales: tiempo y horas. |
| **Números** | `72% · 40%` (tiempo · horas). Opción: mostrar la **diferencia** `−32%` (horas − tiempo; verde si ≥ 0, rojo si vas atrasado). |
| **Velocímetro** | Semicírculo: la zona coloreada es el tiempo del sprint y la aguja las horas; aguja antes del final de la zona = atrasado. |
| **Ícono** | El ícono de calendario de siempre. |

Las vistas del sprint se **atenúan y muestran `—`** si no hay sprint activo, y la
parte de horas se atenúa si falta la estimación — así nunca se confunde "sin
datos" con un 0% real.

- **Tooltip** (pasando el mouse): horas de hoy contra el objetivo, total de la
  semana (L–V, más el fin de semana si hubo), estado del sprint, cuándo
  **finaliza** el sprint (`Finaliza mié 31/12, 18:00`), errores y hora de la
  última actualización. La misma fecha de fin aparece en el pie del popup, a la
  derecha de las horas de Jira / Clockify.
- **Punto rojo**: el sprint va **atrasado** — 85% del tiempo o más con menos
  del 99% de las horas cargadas (la misma condición que hace parpadear el
  anillo *Horas*). En las vistas con datos el punto tiene su propio lugar y no
  tapa números ni anillos.
- En modo **Jira / Clockify** las vistas usan las horas de **Jira**; las de
  Clockify aparecen en el tooltip. En modo **Clockify** usan Clockify.
- Con la **segunda instancia de Jira** activa, *Hoy* y *Semana* suman
  **Jira 1 + Jira 2** (el tooltip muestra el desglose); los anillos y la alerta
  de sprint usan Jira 1, igual que el panel inferior del popup.
- **Datos siempre de la semana actual**: el panel carga la semana al iniciar
  Plasma y la refresca cada *N* minutos (*General → Actualizar cada*, 15 por
  defecto; 0 = solo al iniciar y al usar el popup). Mientras el popup está
  abierto no la recarga por su cuenta, y al cerrarlo el popup vuelve a la
  semana actual si habías navegado a otra.

---

## Configuración

### Pestaña *General*

| Campo | Default | Notas |
|---|---|---|
| Modo de vista | `9h` | `9h` = 09:00–18:00 ; `24h` = 00:00–24:00 |
| Ancho/alto popup | 1100 × 650 | en píxeles |
| Objetivo diario (h) | 8 | usado para el diff de la fila de totales |
| JQL del picker | `assignee = currentUser() AND statusCategory != Done` | para el modal de crear worklog de Jira |
| Máx. issues picker | 50 | |
| Mostrar título Jira | off | si está on, los bloques Jira muestran `CP-XXXX: título`; off muestra solo `CP-XXXX` |
| Logs | on | activa `console.log` para los stores Jira y Clockify |
| Vista del panel | `Hoy` | `Hoy`, `Semana`, `Anillos` o `Solo el ícono` (también con la rueda del mouse) |
| Actualizar cada (min) | 15 | recarga de la semana actual y del sprint para el panel; 0 = desactivado |

### Pestaña *Jira*

Site URL + email + API token + botón de prueba. **Compartido** con el
plasmoide *Categorized ToDo* via `~/.config/categorizedtodorc`.

### Pestaña *Clockify*

| Campo | Notas |
|---|---|
| API key | Generala en Clockify → Perfil → Settings → API. Botón **Probar** dispara `GET /user` para validar. |
| Workspace ID | Opcional. Vacío = se autoresuelve a tu workspace por defecto en la primera sync. |
| Proyecto por defecto (ID) | Usado por el modal cuando creás una entrada nueva, y por el sync Jira → Clockify. Vacío = sin proyecto. |
| Billable por defecto | Marca como facturable las nuevas entradas. |

---

## Endpoints usados

### Jira

| Acción | Endpoint |
|--------|----------|
| Usuario actual | `GET /rest/api/3/myself` |
| Worklogs de la semana | `POST /rest/api/3/search/jql` con `worklogAuthor = currentUser() AND worklogDate >= …` + `fields=summary,worklog` |
| Crear / editar / borrar | `POST/PUT/DELETE /rest/api/3/issue/<key>/worklog[/<id>]` |

### Clockify

Auth: header `X-Api-Key`. Base: `https://api.clockify.me/api/v1`.

| Acción | Endpoint |
|--------|----------|
| Usuario actual + workspace | `GET /user` |
| Proyectos (con colores) | `GET /workspaces/{wid}/projects?archived=false` |
| Tags | `GET /workspaces/{wid}/tags?archived=false` |
| Time entries de la semana | `GET /workspaces/{wid}/user/{uid}/time-entries?start=…&end=…` |
| Crear | `POST /workspaces/{wid}/time-entries` |
| Editar | `PUT /workspaces/{wid}/time-entries/{id}` |
| Borrar | `DELETE /workspaces/{wid}/time-entries/{id}` |

Los **colores por proyecto** se leen desde el campo `color` de cada
proyecto y se usan como tinte del bloque en modo Clockify puro. En modo
combinado todos los bloques Clockify son verde claro para distinguirlos
visualmente de Jira.

---

## Sync Jira → Clockify

En modo combinado aparece un botón **"Jira → Clockify"** en el footer.
Lógica:

1. Para cada worklog de Jira en la semana visible, mira si ya existe una
   entrada Clockify con la misma `description` y un `start` ±1 min.
2. Si no existe, crea una nueva con:
   - `start`/`end` = los del worklog Jira
   - `description` = `<issueKey>: <issueSummary>` (ej. `CP-1234: Tarea`)
   - `billable` = el default configurado
   - `projectId` = el default configurado (si lo hay)
3. Muestra `created / skipped / failed` en la barra de estado.

Después del sync se refresca automáticamente la semana.

---

## Segundo Jira

Desde **Configurar → Jira** se puede habilitar una **segunda instancia de
Jira** con credenciales propias (independientes, no compartidas con el
plasmoide ToDo). Sus bloques aparecen en los modos Jira y Jira/Clockify con
un **color configurable por instancia** (se dibujan translúcidos; por
defecto violeta el 1 y verde azulado el 2), compartiendo la misma columna.

En el modal de cargar horas, con 2 Jiras aparecen **dos pestañas** (Jira 1
/ Jira 2), cada una con su lista de issues y un combo de orden (horas desc
/ código / estado). El botón **Jira → Clockify** usa el **mapeo por
instancia** que se configura en **Configurar → Clockify** (Jira 1 → proyecto
X, Jira 2 → proyecto Y), así cada Jira sincroniza a su proyecto sin
solaparse. El panel inferior (anillos / subtareas / heatmap) sigue atado al
primer Jira.

---

## Google Calendar (solo lectura)

Botón de **tilde arriba a la derecha** del popup: prende/apaga la vista de
los eventos de Google Calendar como **bloques rojos translúcidos detrás**
del worklog. Son **inamovibles** y **no seleccionables**; quedan por
detrás, así que podés cargar horas "encima". En modo **Jira/Clockify** el
bloque ocupa el **ancho completo** de la columna (las dos mitades como uno
solo).

Auth por OAuth de dispositivo (sin servidor local): se autoriza una sola
vez con un código corto y se guarda un refresh token. Paso a paso de cómo
crear el cliente OAuth en Google Cloud (plan gratuito) y elegir el
calendario en **[docs/GOOGLE_CALENDAR.md](docs/GOOGLE_CALENDAR.md)**.

---

## Drag-to-create

- En modos puros (Jira o Clockify): drag vertical → modal de la fuente
  correspondiente.
- En modo combinado: la **mitad izquierda** del día abre el modal de
  Jira, la **mitad derecha** abre el modal de Clockify. El rectángulo
  semi-transparente del drag se ajusta al ancho de la mitad presionada.

Cada paso del drag snapea a slots de 30 min.

---

## Instalación

```bash
cd worklog-plasmoid
./install.sh             # instala / upgradea
./install.sh --dev       # symlink para desarrollo
./install.sh --uninstall # remover

# Recargar Plasma:
systemctl --user restart plasma-plasmashell
```

O a mano, sin el script (paquete `plasma-sdk` para `plasmoidviewer`):

```bash
kpackagetool6 -t Plasma/Applet -u package   # o -i si no estaba instalado
plasmoidviewer -a package                   # prueba aislada
journalctl --user -f | grep -iE "qml|plasma"
```

Como el `Id` del plugin no cambió, al actualizar desde la versión de Plasma 5 el
widget conserva su configuración.

---

## Limitaciones conocidas

- Solo se trabajan worklogs/entries propios del usuario autenticado.
- Comentarios Jira se envían/reciben como ADF *plain text* (1 párrafo).
- Tags de Clockify: multi-select, pero no se pueden crear desde el
  plasmoide (usá la UI de Clockify para eso).
- Drag dentro de un único día. Span multi-día → crear dos entradas.
- Sync de la semana es **manual** (botón ↻).
- En modo Clockify puro, los bloques se colorean con el color del
  proyecto solo si el proyecto tiene uno seteado en Clockify; si no, se
  usa un verde claro por defecto.

---

## Debugging

Toggle de logs en cada pestaña (Jira / Clockify). El botón **ⓘ** del
popup muestra el log combinado de los dos stores incluso si los toggles
de consola están off.

Para mirar por journalctl:

```bash
journalctl --user -f _COMM=plasmashell | grep -E '\[JiraWorklog\]|\[Clockify\]'
```

---

## Licencia

MIT.
