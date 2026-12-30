import Foundation
import AtolyemKit

struct AgentPreparationMode {
    let dryRun: Bool
    let supportSplitZ: Float?

    init(_ arguments: [String: Any]) throws {
        if let value = arguments["dryRun"] {
            guard let flag = value as? NSNumber, CFGetTypeID(flag) == CFBooleanGetTypeID() else {
                throw ArchiveError("dryRun yalnız true veya false olabilir.")
            }
            dryRun = flag.boolValue
        } else {
            dryRun = false
        }
        if let value = arguments["supportSplitZ"] {
            guard dryRun, let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
                  number.floatValue.isFinite, number.floatValue > 0 else {
                throw ArchiveError("supportSplitZ yalnız denemede pozitif bir yükseklik olabilir.")
            }
            supportSplitZ = number.floatValue
        } else {
            supportSplitZ = nil
        }
    }
}
