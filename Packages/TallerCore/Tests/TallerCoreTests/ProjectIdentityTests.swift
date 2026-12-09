import Testing
@testable import TallerCore

@Suite struct ProjectIdentityTests {
    @Test func conGitLaClaveEsElCommonDir() {
        #expect(ProjectIdentity.key(path: "/r/ACME2/Modules", commonDir: "/r/ACME2/.git") == "/r/ACME2/.git")
    }

    @Test func sinGitLaClaveEsLaRutaResuelta() {
        // /usr/bin existe y no es un enlace, así que la expectativa no depende de la máquina.
        #expect(ProjectIdentity.key(path: "/usr/x/../bin", commonDir: nil) == "/usr/bin")
    }

    @Test func nombreDelRepoSinPuntoGit() {
        #expect(ProjectIdentity.name(key: "/r/ACME2/.git") == "ACME2")
        #expect(ProjectIdentity.name(key: "/r/bare.git") == "bare")
        #expect(ProjectIdentity.name(key: "/r/carpeta") == "carpeta")
    }
}
