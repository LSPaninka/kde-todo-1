/*
 * configGeneral.qml - General tab.
 * Bindings to KCfg entries via the cfg_* alias / property pattern.
 */

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    id: page

    // Plasma 6 also assigns cfg_<key>Default; declare them to avoid warnings.
    property var cfg_worklogViewModeDefault
    property var cfg_worklogPopupWidthDefault
    property var cfg_worklogPopupHeightDefault
    property var cfg_worklogModalWidthDefault
    property var cfg_worklogModalHeightDefault
    property var cfg_worklogDailyTargetHoursDefault
    property var cfg_worklogIssueJqlDefault
    property var cfg_worklogIssueMaxDefault
    property var cfg_worklogShowIssueSummaryDefault
    property var cfg_worklogShowSprintGaugesDefault
    property var cfg_worklogShowSubtaskTableDefault
    property var cfg_worklogSubtaskJqlDefault
    property var cfg_worklogSubtaskShowParentDefault
    property var cfg_worklogSprintStrategyDefault
    property var cfg_worklogSprintFieldDefault
    property var cfg_worklogSprintBoardIdDefault
    property var cfg_worklogRemainingModeDefault
    property var cfg_worklogDebugDefault
    property var cfg_worklogPanelViewDefault
    property var cfg_worklogPanelRefreshMinutesDefault
    property var cfg_worklogPanelStackedLabelsDefault
    property var cfg_worklogPanelNumbersDeltaDefault

    property string cfg_worklogViewMode: "9h"
    property alias  cfg_worklogPopupWidth:        popupW.value
    property alias  cfg_worklogPopupHeight:       popupH.value
    property alias  cfg_worklogModalWidth:        modalW.value
    property alias  cfg_worklogModalHeight:       modalH.value
    property alias  cfg_worklogDailyTargetHours:  targetSpin.value
    property alias  cfg_worklogIssueJql:          jqlField.text
    property alias  cfg_worklogIssueMax:          maxSpin.value
    property alias  cfg_worklogShowIssueSummary:  showSummaryCheck.checked
    property alias  cfg_worklogShowSprintGauges:  sprintGaugesCheck.checked
    property alias  cfg_worklogShowSubtaskTable:  subtaskTableCheck.checked
    property alias  cfg_worklogSubtaskJql:        subtaskJqlField.text
    property alias  cfg_worklogSubtaskShowParent: subtaskShowParentCheck.checked
    property string cfg_worklogSprintStrategy:    "subtask-customfield"
    property alias  cfg_worklogSprintField:       sprintFieldField.text
    property alias  cfg_worklogSprintBoardId:     sprintBoardIdSpin.value
    property string cfg_worklogRemainingMode:     "api"
    property alias  cfg_worklogDebug:             debugCheck.checked
    property string cfg_worklogPanelView:         "today"
    property alias  cfg_worklogPanelRefreshMinutes: panelRefreshSpin.value
    property bool   cfg_worklogPanelStackedLabels: false
    property bool   cfg_worklogPanelNumbersDelta:  false

    ButtonGroup { id: viewGroup }

    ButtonGroup { id: sprintStrategyGroup }

    ButtonGroup { id: remainingModeGroup }

    ButtonGroup { id: panelViewGroup }

    Kirigami.FormLayout {
        RowLayout {
            Kirigami.FormData.label: i18n("Modo de vista:")
            spacing: Kirigami.Units.smallSpacing

            RadioButton {
                ButtonGroup.group: viewGroup
                text: i18n("9h (09:00 – 18:00)")
                checked: page.cfg_worklogViewMode === "9h"
                onToggled: if (checked) page.cfg_worklogViewMode = "9h"
            }
            RadioButton {
                ButtonGroup.group: viewGroup
                text: i18n("24h (00:00 – 24:00)")
                checked: page.cfg_worklogViewMode === "24h"
                onToggled: if (checked) page.cfg_worklogViewMode = "24h"
            }
        }

        Item { Kirigami.FormData.isSection: true }

        SpinBox {
            id: popupW
            Kirigami.FormData.label: i18n("Ancho del popup (px):")
            from: 600
            to: 2200
            stepSize: 20
        }
        SpinBox {
            id: popupH
            Kirigami.FormData.label: i18n("Alto del popup (px):")
            from: 400
            to: 1500
            stepSize: 20
        }

        SpinBox {
            id: modalW
            Kirigami.FormData.label: i18n("Ancho del modal (px):")
            from: 420
            to: 1600
            stepSize: 20
        }
        SpinBox {
            id: modalH
            Kirigami.FormData.label: i18n("Alto del modal (px):")
            from: 360
            to: 1200
            stepSize: 20
        }

        Item { Kirigami.FormData.isSection: true }

        SpinBox {
            id: targetSpin
            Kirigami.FormData.label: i18n("Objetivo diario (h):")
            from: 0
            to: 24
            stepSize: 1
        }

        // -------- Panel (compact) view --------
        Item {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Vista del panel")
        }

        ColumnLayout {
            Kirigami.FormData.label: i18n("Muestra:")
            spacing: 2

            // Same order as the mouse-wheel cycle (CompactRepresentation._views).
            // "sub" marks the views that have an extra option, shown indented.
            Repeater {
                model: [
                    { value: "today",      text: i18n("Hoy — horas cargadas hoy y barra contra el objetivo diario") },
                    { value: "week",       text: i18n("Semana — mini-barras de lunes a viernes") },
                    { value: "rings",      text: i18n("Anillos separados — Sprint (tiempo) y Horas (cargadas)") },
                    { value: "bullet",     text: i18n("Barra con marcador — horas cargadas; la línea marca el tiempo del sprint") },
                    { value: "stacked",    text: i18n("Barras apiladas — tiempo del sprint arriba, horas abajo"), sub: "stacked" },
                    { value: "concentric", text: i18n("Anillos concéntricos — exterior: tiempo, interior: horas") },
                    { value: "ringtick",   text: i18n("Anillo con marca — horas; la marca indica el tiempo del sprint") },
                    { value: "thermo",     text: i18n("Termómetros — dos barras verticales (tiempo, horas)") },
                    { value: "numbers",    text: i18n("Números — «72% · 40%»"), sub: "numbers" },
                    { value: "gauge",      text: i18n("Velocímetro — zona: tiempo del sprint, aguja: horas") },
                    { value: "icon",       text: i18n("Solo el ícono") }
                ]
                delegate: ColumnLayout {
                    spacing: 0
                    RadioButton {
                        ButtonGroup.group: panelViewGroup
                        text: modelData.text
                        checked: page.cfg_worklogPanelView === modelData.value
                        onToggled: if (checked) page.cfg_worklogPanelView = modelData.value
                    }
                    CheckBox {
                        visible: modelData.sub === "stacked"
                        Layout.leftMargin: Kirigami.Units.gridUnit * 1.5
                        text: i18n("Mostrar el % adentro de cada barra")
                        checked: page.cfg_worklogPanelStackedLabels
                        onToggled: page.cfg_worklogPanelStackedLabels = checked
                    }
                    CheckBox {
                        visible: modelData.sub === "numbers"
                        Layout.leftMargin: Kirigami.Units.gridUnit * 1.5
                        text: i18n("Mostrar la diferencia (horas − tiempo, p. ej. «−32%»)")
                        checked: page.cfg_worklogPanelNumbersDelta
                        onToggled: page.cfg_worklogPanelNumbersDelta = checked
                    }
                }
            }
        }

        SpinBox {
            id: panelRefreshSpin
            Kirigami.FormData.label: i18n("Actualizar cada (min):")
            from: 0
            to: 240
            stepSize: 5
        }

        Label {
            Layout.fillWidth: true
            Layout.preferredWidth: 420
            wrapMode: Text.WordWrap
            opacity: 0.65
            text: i18n("La rueda del mouse sobre el widget cambia de vista. Un punto rojo avisa "
                     + "que el sprint va atrasado (85% del tiempo o más con menos del 99% de las "
                     + "horas cargadas). Pasá el mouse para ver el resumen. Con 0 minutos solo se "
                     + "actualiza al iniciar y al usar el popup. En modo Jira/Clockify las vistas "
                     + "usan las horas de Jira; las de Clockify aparecen en el resumen. Con la "
                     + "segunda instancia de Jira activa, se suman Jira 1 + Jira 2 (las vistas del "
                     + "sprint usan Jira 1). Las vistas del sprint se atenúan y muestran «—» cuando "
                     + "no hay sprint activo o falta la estimación de horas.")
        }

        Item { Kirigami.FormData.isSection: true }

        TextField {
            id: jqlField
            Kirigami.FormData.label: i18n("JQL del picker:")
            Layout.fillWidth: true
            placeholderText: "assignee = currentUser() AND statusCategory != Done"
        }

        SpinBox {
            id: maxSpin
            Kirigami.FormData.label: i18n("Máx. issues en el picker:")
            from: 10
            to: 200
            stepSize: 10
        }

        CheckBox {
            id: showSummaryCheck
            Kirigami.FormData.label: i18n("Bloques:")
            text: i18n("Mostrar también el título de la issue (el código siempre se muestra)")
        }

        CheckBox {
            id: sprintGaugesCheck
            Kirigami.FormData.label: i18n("Panel inferior:")
            text: i18n("Mostrar el panel debajo del calendario (anillos Sprint/Horas, tabla de " +
                       "subtareas o heatmap mensual; se alternan con el switch vertical a la " +
                       "derecha del panel)")
        }

        CheckBox {
            id: subtaskTableCheck
            Kirigami.FormData.label: i18n("Tabla de subtareas:")
            text: i18n("Habilitar la tercera sección del panel inferior (tabla de subtareas)")
        }

        TextField {
            id: subtaskJqlField
            Kirigami.FormData.label: i18n("JQL de subtareas:")
            Layout.fillWidth: true
            placeholderText: "issuetype in subTaskIssueTypes() AND assignee = currentUser() AND statusCategory != Done"
            enabled: subtaskTableCheck.checked
        }

        CheckBox {
            id: subtaskShowParentCheck
            Kirigami.FormData.label: i18n("Columna padre:")
            text: i18n("Mostrar la issue madre de cada subtarea (con tooltip del título)")
            enabled: subtaskTableCheck.checked
        }

        CheckBox {
            id: debugCheck
            Kirigami.FormData.label: i18n("Logs:")
            text: i18n("Loggear fetch/parse en plasmashell stdout")
        }

        Item { Kirigami.FormData.isSection: true }

        Label {
            Layout.fillWidth: true
            Layout.preferredWidth: 400
            wrapMode: Text.WordWrap
            opacity: 0.65
            text: i18n("Sprint (experimental) — cómo descubre el plasmoide cuál es tu sprint "
                     + "activo de Jira. La opción «Subtarea + customfield» funciona incluso si "
                     + "solo tenés subtareas asignadas (las historias padre quedan sin asignar). "
                     + "«Board ID» va directo al endpoint de agile y necesita el id del board. "
                     + "«Assignee JQL» es la query original de 0.4.0, útil si tu cuenta tiene "
                     + "issues asignadas a vos directamente.")
        }

        RadioButton {
            Kirigami.FormData.label: i18n("Estrategia:")
            ButtonGroup.group: sprintStrategyGroup
            text: i18n("Subtarea + customfield")
            checked: page.cfg_worklogSprintStrategy === "subtask-customfield"
            onToggled: if (checked) page.cfg_worklogSprintStrategy = "subtask-customfield"
        }
        RadioButton {
            ButtonGroup.group: sprintStrategyGroup
            text: i18n("Board ID (agile)")
            checked: page.cfg_worklogSprintStrategy === "agile-board"
            onToggled: if (checked) page.cfg_worklogSprintStrategy = "agile-board"
        }
        RadioButton {
            ButtonGroup.group: sprintStrategyGroup
            text: i18n("Assignee JQL (legacy 0.4.0)")
            checked: page.cfg_worklogSprintStrategy === "assignee-jql"
            onToggled: if (checked) page.cfg_worklogSprintStrategy = "assignee-jql"
        }

        TextField {
            id: sprintFieldField
            Kirigami.FormData.label: i18n("Custom field:")
            Layout.fillWidth: true
            placeholderText: "customfield_10020"
            enabled: page.cfg_worklogSprintStrategy !== "agile-board"
        }

        SpinBox {
            id: sprintBoardIdSpin
            Kirigami.FormData.label: i18n("Board ID:")
            from: 0
            to: 9999999
            stepSize: 1
            enabled: page.cfg_worklogSprintStrategy === "agile-board"
        }

        Item { Kirigami.FormData.isSection: true }

        Label {
            Layout.fillWidth: true
            Layout.preferredWidth: 400
            wrapMode: Text.WordWrap
            opacity: 0.65
            text: i18n("Horas restantes — cómo calcular las horas «Disponibles» del anillo y "
                     + "la columna derecha del picker. «API» usa el remainingEstimate de Jira. "
                     + "«Calculado» usa originalEstimate − timeSpent, útil cuando "
                     + "remainingEstimate no se va actualizando al cargar horas.")
        }

        RadioButton {
            Kirigami.FormData.label: i18n("Remaining:")
            ButtonGroup.group: remainingModeGroup
            text: i18n("API (remainingEstimate)")
            checked: page.cfg_worklogRemainingMode === "api"
            onToggled: if (checked) page.cfg_worklogRemainingMode = "api"
        }
        RadioButton {
            ButtonGroup.group: remainingModeGroup
            text: i18n("Calculado (original − spent)")
            checked: page.cfg_worklogRemainingMode === "calculated"
            onToggled: if (checked) page.cfg_worklogRemainingMode = "calculated"
        }

        Label {
            Layout.fillWidth: true
            Layout.preferredWidth: 400
            wrapMode: Text.WordWrap
            opacity: 0.65
            text: i18n("Las credenciales de Jira (sitio, email, token) se editan en la pestaña «Jira». "
                     + "Están compartidas con el plasmoide Categorized ToDo, así que si ya tenés ese "
                     + "instalado y configurado, este plasmoide ya las ve.")
        }
    }
}
