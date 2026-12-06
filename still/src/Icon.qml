import QtQuick
import QtQuick.Shapes

// Line icons on a 24 by 24 grid.
Item {
    id: icon
    property string name
    property color color: theme.foreground
    readonly property var paths: ({
        pencil: "M4 20l1-4.5L16.5 4a2.1 2.1 0 0 1 3 3L8 18.5zM14.5 6l3.5 3.5",
        line: "M5 19L19 5",
        arrow: "M5 19L19 5M10 5h9v9",
        rect: "M6 5h12a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2z",
        box: "M6 5h12a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2z",
        circle: "M4 12a8 8 0 1 0 16 0a8 8 0 1 0-16 0",
        marker: "M9 13l7.5-8.5 4 3.5L13 16.5zM9 13l-2.5 4 2 2 4.5-2.5M3 21h8",
        text: "M5 7V5h14v2M12 5v14M9 19h6",
        counter: "M4 12a8 8 0 1 0 16 0a8 8 0 1 0-16 0M10.5 9.5l2-1.5v8",
        pixelate: "M4 4h16v16H4zM4 9.3h16M4 14.7h16M9.3 4v16M14.7 4v16",
        blur: "M12 3.5s6 6 6 10.5a6 6 0 0 1-12 0C6 9.500 12 3.500 12 3.500zM12 17a3 3 0 0 0 3-3",
        invert: "M4 12a8 8 0 1 0 16 0a8 8 0 1 0-16 0M12 4v16M15 5v14M18 7v10",
        grab: "M4 20l1-4 8-8 3 3-8 8zM12 7l5 5M14.500 8.500l2.500-3a2 2 0 0 1 3 3l-3 2.500",
        undo: "M8 5L4 9l4 4M4 9h10a5.500 5.500 0 0 1 0 11H9",
        redo: "M16 5l4 4-4 4M20 9H10a5.500 5.500 0 0 0 0 11h5",
        trash: "M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13M10 11v5M14 11v5",
        ocr: "M4 8V4h4M16 4h4v4M20 16v4h-4M8 20H4v-4M8 9h8M8 12h8M8 15h5",
        pin: "M9 4h6l-1 6 3 3v2H7v-2l3-3zM12 15v6",
        open: "M14 4h6v6M20 4l-9 9M18 14v6H4V6h6",
        upload: "M12 15V4M7.500 8.500L12 4l4.500 4.500M4 15v5h16v-5",
        save: "M12 4v11M7.500 10.500L12 15l4.500-4.500M4 15v5h16v-5",
        copy: "M9 9h11v11H9zM15 9V4H4v11h5",
        settings: "M4 7h9M17 7h3M4 17h3M11 17h9M13 7a2 2 0 1 0 4 0a2 2 0 1 0-4 0M7 17a2 2 0 1 0 4 0a2 2 0 1 0-4 0",
        close: "M6 6l12 12M18 6L6 18"
    })
    implicitWidth: 18
    implicitHeight: 18
    Shape {
        width: 24; height: 24
        scale: icon.width / 24
        transformOrigin: Item.TopLeft
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: icon.color
            strokeWidth: 1.7
            fillColor: icon.name === "box" ? icon.color : "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: icon.paths[icon.name] || "" }
        }
    }
}
