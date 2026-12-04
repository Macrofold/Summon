import Foundation
import SQLite3

public enum SQLiteError: LocalizedError, Sendable {
    case openFailed(code: Int32, message: String)
    case prepareFailed(code: Int32, sql: String, message: String)
    case stepFailed(code: Int32, message: String)
    case executionFailed(code: Int32, message: String)
    case corruptionDetected(String)

    public var errorDescription: String? {
        switch self {
        case .openFailed(let code, let message):
            return "SQLite open failed (\(code)): \(message)"
        case .prepareFailed(let code, _, let message):
            return "SQLite prepare failed (\(code)): \(message)"
        case .stepFailed(let code, let message):
            return "SQLite step failed (\(code)): \(message)"
        case .executionFailed(let code, let message):
            return "SQLite execution failed (\(code)): \(message)"
        case .corruptionDetected(let detail):
            return "SQLite integrity check failed: \(detail)"
        }
    }
}

public enum SQLiteValue: Sendable {
    case null
    case integer(Int64)
    case real(Double)
    case text(String)
    case blob(Data)
}

/// Thin zero-dependency Swift 6 wrapper around macOS's built-in `/usr/lib/libsqlite3.dylib`
/// (`PRAGMA journal_mode = WAL`, `synchronous = NORMAL`, `foreign_keys = ON`, prepared statement cache).
///
/// Ownership contract: NOT thread-safe on its own; every call MUST execute on the single serial
/// persistence queue owned by `CanvasStorePersistence` so `@MainActor` never blocks on disk I/O.
public final class SQLiteDatabase {
    private static let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    public let fileURL: URL
    private var db: OpaquePointer?
    private var statementCache: [String: OpaquePointer] = [:]
    private var isInTransaction: Bool = false

    public init(fileURL: URL) throws {
        self.fileURL = fileURL
        try openAndConfigure()
    }

    deinit {
        close()
    }

    private func openAndConfigure() throws {
        let fm = FileManager.default
        let dir = fileURL.deletingLastPathComponent()
        if !fm.fileExists(atPath: dir.path) {
            try fm.createDirectory(
                at: dir,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
        }

        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        let rc = sqlite3_open_v2(fileURL.path, &handle, flags, nil)
        guard rc == SQLITE_OK, let opened = handle else {
            let msg = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "Unable to allocate database handle"
            if let handle { sqlite3_close(handle) }
            throw SQLiteError.openFailed(code: rc, message: msg)
        }
        self.db = opened

        // Enforce strict owner-only 0600 POSIX permissions on the SQLite file immediately after open/creation.
        try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)

        try executeRaw("PRAGMA journal_mode = WAL;")
        try executeRaw("PRAGMA synchronous = NORMAL;")
        try executeRaw("PRAGMA foreign_keys = ON;")
        try executeRaw("PRAGMA busy_timeout = 5000;")
        try executeRaw("PRAGMA temp_store = MEMORY;")
    }

    public func close() {
        for (_, stmt) in statementCache {
            sqlite3_finalize(stmt)
        }
        statementCache.removeAll()
        if let db {
            sqlite3_close_v2(db)
            self.db = nil
        }
    }

    /// Runs fast startup integrity verification (`PRAGMA quick_check(1)`).
    public func runQuickCheck() throws {
        let result: String? = try queryScalar("PRAGMA quick_check(1);") { stmt in
            Self.columnString(stmt, index: 0) ?? ""
        }
        guard result?.lowercased() == "ok" else {
            throw SQLiteError.corruptionDetected(result ?? "empty quick_check output")
        }
    }

    /// Reads `PRAGMA user_version`.
    public func userVersion() throws -> Int32 {
        let version: Int64? = try queryScalar("PRAGMA user_version;") { stmt in
            sqlite3_column_int64(stmt, 0)
        }
        return Int32(version ?? 0)
    }

    public func setUserVersion(_ version: Int32) throws {
        try executeRaw("PRAGMA user_version = \(version);")
    }

    /// Runs `PRAGMA wal_checkpoint(TRUNCATE)` for orderly Quit and safe App Group directory migration.
    public func checkpointTruncate() {
        guard let db else { return }
        _ = sqlite3_wal_checkpoint_v2(db, nil, SQLITE_CHECKPOINT_TRUNCATE, nil, nil)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
    }

    /// Writes a crash-consistent standalone SQLite snapshot using `VACUUM INTO` (used before `.replaceWorkspace` import).
    public func vacuumInto(destinationURL: URL) throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: destinationURL.path) {
            try fm.removeItem(at: destinationURL)
        }
        let escapedPath = destinationURL.path.replacingOccurrences(of: "'", with: "''")
        try executeRaw("VACUUM INTO '\(escapedPath)';")
        try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: destinationURL.path)
    }

    public func executeRaw(_ sql: String) throws {
        guard let db else { throw SQLiteError.executionFailed(code: SQLITE_MISUSE, message: "Database closed") }
        var errMsg: UnsafeMutablePointer<CChar>?
        let rc = sqlite3_exec(db, sql, nil, nil, &errMsg)
        if rc != SQLITE_OK {
            let message = errMsg.map { String(cString: $0) } ?? String(cString: sqlite3_errmsg(db))
            if let errMsg { sqlite3_free(errMsg) }
            throw SQLiteError.executionFailed(code: rc, message: message)
        }
    }

    /// Executes `body` inside an atomic `BEGIN IMMEDIATE ... COMMIT` transaction (nested calls reuse the outer transaction).
    @discardableResult
    public func inImmediateTransaction<T>(_ body: () throws -> T) throws -> T {
        if isInTransaction {
            return try body()
        }
        try executeRaw("BEGIN IMMEDIATE;")
        isInTransaction = true
        do {
            let result = try body()
            try executeRaw("COMMIT;")
            isInTransaction = false
            return result
        } catch {
            isInTransaction = false
            try? executeRaw("ROLLBACK;")
            throw error
        }
    }

    public func execute(_ sql: String, bindings: [SQLiteValue] = []) throws {
        let stmt = try cachedStatement(for: sql)
        defer {
            sqlite3_reset(stmt)
            sqlite3_clear_bindings(stmt)
        }
        try bind(bindings, to: stmt)
        let rc = sqlite3_step(stmt)
        guard rc == SQLITE_DONE || rc == SQLITE_ROW else {
            throw SQLiteError.stepFailed(code: rc, message: currentErrorMessage())
        }
    }

    public func query<T>(
        _ sql: String,
        bindings: [SQLiteValue] = [],
        cacheStatement: Bool = true,
        mapRow: (OpaquePointer) throws -> T
    ) throws -> [T] {
        let stmt: OpaquePointer
        if cacheStatement {
            stmt = try cachedStatement(for: sql)
        } else {
            stmt = try prepareTransientStatement(for: sql)
        }
        defer {
            if cacheStatement {
                sqlite3_reset(stmt)
                sqlite3_clear_bindings(stmt)
            } else {
                sqlite3_finalize(stmt)
            }
        }
        try bind(bindings, to: stmt)

        var rows: [T] = []
        while true {
            let rc = sqlite3_step(stmt)
            if rc == SQLITE_ROW {
                rows.append(try mapRow(stmt))
            } else if rc == SQLITE_DONE {
                break
            } else {
                throw SQLiteError.stepFailed(code: rc, message: currentErrorMessage())
            }
        }
        return rows
    }

    public func queryScalar<T>(
        _ sql: String,
        bindings: [SQLiteValue] = [],
        mapRow: (OpaquePointer) throws -> T
    ) throws -> T? {
        let stmt = try cachedStatement(for: sql)
        defer {
            sqlite3_reset(stmt)
            sqlite3_clear_bindings(stmt)
        }
        try bind(bindings, to: stmt)
        let rc = sqlite3_step(stmt)
        if rc == SQLITE_ROW {
            return try mapRow(stmt)
        }
        if rc == SQLITE_DONE {
            return nil
        }
        throw SQLiteError.stepFailed(code: rc, message: currentErrorMessage())
    }

    // MARK: - Prepared Statement & Column Helpers

    private func prepareTransientStatement(for sql: String) throws -> OpaquePointer {
        guard let db else {
            throw SQLiteError.prepareFailed(code: SQLITE_MISUSE, sql: sql, message: "Database closed")
        }
        var stmt: OpaquePointer?
        let rc = sqlite3_prepare_v2(db, sql, -1, &stmt, nil)
        guard rc == SQLITE_OK, let prepared = stmt else {
            throw SQLiteError.prepareFailed(code: rc, sql: sql, message: currentErrorMessage())
        }
        return prepared
    }

    private func cachedStatement(for sql: String) throws -> OpaquePointer {
        guard let db else {
            throw SQLiteError.prepareFailed(code: SQLITE_MISUSE, sql: sql, message: "Database closed")
        }
        if let existing = statementCache[sql] {
            sqlite3_reset(existing)
            sqlite3_clear_bindings(existing)
            return existing
        }
        var stmt: OpaquePointer?
        let rc = sqlite3_prepare_v2(db, sql, -1, &stmt, nil)
        guard rc == SQLITE_OK, let prepared = stmt else {
            throw SQLiteError.prepareFailed(code: rc, sql: sql, message: currentErrorMessage())
        }
        // Cap cached statement count to bound SQLite memory if callers pass varied SQL strings.
        if statementCache.count >= 256 {
            for (_, cached) in statementCache {
                sqlite3_finalize(cached)
            }
            statementCache.removeAll(keepingCapacity: true)
        }
        statementCache[sql] = prepared
        return prepared
    }

    private func bind(_ values: [SQLiteValue], to stmt: OpaquePointer) throws {
        for (offset, value) in values.enumerated() {
            let idx = Int32(offset + 1)
            let rc: Int32
            switch value {
            case .null:
                rc = sqlite3_bind_null(stmt, idx)
            case .integer(let v):
                rc = sqlite3_bind_int64(stmt, idx, v)
            case .real(let v):
                rc = sqlite3_bind_double(stmt, idx, v)
            case .text(let s):
                // Pass explicit UTF-8 byte length so embedded NUL bytes never silently truncate text.
                let utf8 = Array(s.utf8)
                rc = utf8.withUnsafeBytes { rawBuf in
                    let ptr = rawBuf.baseAddress?.assumingMemoryBound(to: CChar.self)
                    return sqlite3_bind_text(stmt, idx, ptr, Int32(utf8.count), Self.sqliteTransient)
                }
            case .blob(let data):
                rc = data.withUnsafeBytes { rawBuf in
                    sqlite3_bind_blob(stmt, idx, rawBuf.baseAddress, Int32(data.count), Self.sqliteTransient)
                }
            }
            guard rc == SQLITE_OK else {
                throw SQLiteError.stepFailed(code: rc, message: currentErrorMessage())
            }
        }
    }

    private func currentErrorMessage() -> String {
        guard let db else { return "Database closed" }
        return String(cString: sqlite3_errmsg(db))
    }

    public static func columnString(_ stmt: OpaquePointer, index: Int32) -> String? {
        guard sqlite3_column_type(stmt, index) != SQLITE_NULL,
              let ptr = sqlite3_column_text(stmt, index) else {
            return nil
        }
        return String(cString: ptr)
    }

    public static func columnInt64(_ stmt: OpaquePointer, index: Int32) -> Int64? {
        guard sqlite3_column_type(stmt, index) != SQLITE_NULL else { return nil }
        return sqlite3_column_int64(stmt, index)
    }

    public static func columnDouble(_ stmt: OpaquePointer, index: Int32) -> Double? {
        guard sqlite3_column_type(stmt, index) != SQLITE_NULL else { return nil }
        return sqlite3_column_double(stmt, index)
    }

    public static func columnBool(_ stmt: OpaquePointer, index: Int32) -> Bool {
        sqlite3_column_int64(stmt, index) != 0
    }
}
