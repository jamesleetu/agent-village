import Darwin
import Foundation

/// 마을이 켜져 있다는 표시. 도우미는 이 잠금을 보고, 꺼져 있으면 커밋한 사실만 남긴다.
/// 앱이 갑자기 죽어도 커널이 풀어 준다.
final class InstanceLock {
    private var fd: Int32 = -1

    /// 이미 다른 마을이 잡고 있으면 nil.
    init?(url: URL) {
        fd = open(url.path, O_RDWR | O_CREAT | O_CLOEXEC, 0o600)
        guard fd >= 0 else { return nil }
        var l = flock()
        l.l_type = Int16(F_WRLCK)
        l.l_whence = Int16(SEEK_SET)
        guard fcntl(fd, F_SETLK, &l) == 0 else { close(fd); fd = -1; return nil }
    }

    func release() {
        if fd >= 0 { close(fd) }
        fd = -1
    }

    deinit { release() }
}
