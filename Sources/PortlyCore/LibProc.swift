import Darwin

/// Thin wrappers over libproc. Every failure, including `EPERM` and processes exiting mid-read, yields an empty
/// result: during a scan both are routine.
enum LibProc {
    static func allPIDs() -> [pid_t] {
        listing(of: pid_t.self) { buffer, bytes in
            proc_listpids(UInt32(PROC_ALL_PIDS), 0, buffer, bytes)
        }
        .filter { $0 > 0 }
    }

    static func sockets(of pid: pid_t) -> [socket_fdinfo] {
        let descriptors = listing(of: proc_fdinfo.self) { buffer, bytes in
            proc_pidinfo(pid, PROC_PIDLISTFDS, 0, buffer, bytes)
        }
        return descriptors.compactMap { entry in
            guard entry.proc_fdtype == UInt32(PROX_FDTYPE_SOCKET) else { return nil }
            var info = socket_fdinfo()
            let size = Int32(MemoryLayout<socket_fdinfo>.size)
            guard proc_pidfdinfo(pid, entry.proc_fd, PROC_PIDFDSOCKETINFO, &info, size) == size else { return nil }
            return info
        }
    }

    /// Both calls report a byte count: with a nil buffer, the size needed; with a buffer, the bytes written.
    /// The table can grow between the two calls, so the buffer gets headroom, and a completely filled buffer is
    /// treated as possibly truncated and retried larger.
    private static func listing<Element>(
        of _: Element.Type, _ call: (UnsafeMutableRawPointer?, Int32) -> Int32
    ) -> [Element] {
        let stride = MemoryLayout<Element>.stride
        let needed = call(nil, 0)
        guard needed > 0 else { return [] }
        var capacity = Int(needed) / stride + 32

        for attempt in 0..<4 {
            let elements = [Element](unsafeUninitializedCapacity: capacity) { buffer, count in
                let bytes = Int32(clamping: capacity * stride)
                let written = call(UnsafeMutableRawPointer(buffer.baseAddress), bytes)
                count = max(0, min(Int(written) / stride, capacity))
            }
            if elements.count < capacity || attempt == 3 { return elements }
            capacity *= 2
        }
        return []
    }
}
