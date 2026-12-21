/// Kamerası fareyle oynatılan çizici; katman ve model önizlemesi.
@MainActor protocol CameraControlled: AnyObject {
    var camera: ToolpathCamera { get set }
}
