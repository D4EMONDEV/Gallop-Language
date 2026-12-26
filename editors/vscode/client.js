// Parle à « gallop lsp », selon le protocole LSP. Ne connaît rien de VS Code.
"use strict";
const { spawn } = require("child_process");

class Client {
    // `events` : notice(method, params), stopped(problem) si le programme s'arrête sans qu'on l'ait demandé.
    constructor(program, events) {
        this.events = events;
        this.waiting = new Map();   // les demandes sans réponse, par numéro
        this.next = 1;
        this.buffer = Buffer.alloc(0);
        this.errors = "";           // la fin de ce qu'il écrit sur la sortie d'erreur
        this.isStopped = false;
        this.process = spawn(program, ["lsp"], { stdio: "pipe" });
        this.process.on("error", (error) => this.stop({ code: error.code, text: error.message }));
        this.process.on("exit", (code, signal) => this.stop({ code: signal || code, text: this.errors.trim() }));
        this.process.stdin.on("error", () => {});   // il vient de s'arrêter : « exit » suit
        this.process.stderr.on("data", (data) => { this.errors = (this.errors + data).slice(-2000); });
        this.process.stdout.on("data", (data) => this.receive(data));
    }

    stop(problem) {
        if (this.isStopped) return;
        this.isStopped = true;
        for (const { reject } of this.waiting.values()) reject(new Error("gallop lsp s'est arrêté"));
        this.waiting.clear();
        this.events.stopped(problem);
    }

    receive(data) {
        this.buffer = Buffer.concat([this.buffer, data]);
        while (true) {
            const end = this.buffer.indexOf("\r\n\r\n");
            if (end < 0) return;
            const size = Number(/Content-Length: (\d+)/i.exec(this.buffer.toString("latin1", 0, end))[1]);
            if (this.buffer.length < end + 4 + size) return;
            const body = this.buffer.toString("utf8", end + 4, end + 4 + size);
            this.buffer = this.buffer.subarray(end + 4 + size);
            this.handle(JSON.parse(body));
        }
    }

    handle(message) {
        if (message.id === undefined || message.id === null) {
            if (message.method) this.events.notice(message.method, message.params);
            return;
        }
        const asked = this.waiting.get(message.id);
        if (!asked) return;
        this.waiting.delete(message.id);
        if (message.error) asked.reject(new Error(message.error.message));
        else asked.resolve(message.result);
    }

    send(message) {
        if (this.isStopped) return;
        const body = Buffer.from(JSON.stringify({ jsonrpc: "2.0", ...message }), "utf8");
        this.process.stdin.write(`Content-Length: ${body.length}\r\n\r\n`);
        this.process.stdin.write(body);
    }

    tell(method, params) {
        this.send({ method, params });
    }

    ask(method, params) {
        if (this.isStopped) return Promise.reject(new Error("gallop lsp s'est arrêté"));
        const id = this.next++;
        return new Promise((resolve, reject) => {
            this.waiting.set(id, { resolve, reject });
            this.send({ id, method, params });
        });
    }

    // Arrêt demandé : `stopped` n'est pas appelé.
    close() {
        if (this.isStopped) return;
        this.ask("shutdown", null).catch(() => {});
        this.tell("exit", null);
        this.isStopped = true;
        for (const { reject } of this.waiting.values()) reject(new Error("gallop lsp a été arrêté"));
        this.waiting.clear();
        this.process.stdin.end();
        setTimeout(() => this.process.kill(), 2000).unref();
    }
}

module.exports = { Client };
