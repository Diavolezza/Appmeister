import Foundation
import SQLite3

/// Creative Cloud führt seine Version in einer eigenen Datenbank. Im Info.plist bleibt bei kleinen Updates die alte Nummer stehen.
enum AdobeVersion {
    static func creativeCloud(database: String = "/Applications/Utilities/Adobe Creative Cloud/pim.db") -> String? {
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        guard sqlite3_open_v2(database, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else { return nil }
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        let query = "SELECT value FROM pim_meta WHERE key = 'application_version'"
        guard sqlite3_prepare_v2(db, query, -1, &statement, nil) == SQLITE_OK,
              sqlite3_step(statement) == SQLITE_ROW, let text = sqlite3_column_text(statement, 0) else { return nil }
        return String(cString: text)
    }
}
