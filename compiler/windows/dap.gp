// Suivre un programme pas à pas n'existe que sous Linux. Ce fichier remplace compiler/dap.gp dans gallop.exe, qui le dit avant d'en arriver là.
import m_debug;

class DebugSession {
    constructor(map: DebugMap, exe: string, args: string[]) { }
    method(int?) run(address: string) { return null; }
}
