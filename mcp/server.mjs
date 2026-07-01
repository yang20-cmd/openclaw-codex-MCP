#!/usr/bin/env node
import { spawn } from "node:child_process";
import { readFile } from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { Server } from "@modelcontextprotocol/sdk/server/index.js";
import { StdioServerTransport } from "@modelcontextprotocol/sdk/server/stdio.js";
import { CallToolRequestSchema, ListToolsRequestSchema } from "@modelcontextprotocol/sdk/types.js";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const rootDir = path.resolve(__dirname, "..");
const defaultConfigPath = path.join(rootDir, "config", "openclaw-relay.json");

const tools = [
  {
    name: "send_openclaw_message",
    description:
      "Relay a message to OpenClaw by calling the openclaw agent CLI. Example: '让openclaw提醒我明天早上九点起床' becomes '提醒我明天早上九点起床'.",
    inputSchema: {
      type: "object",
      properties: {
        text: { type: "string" },
        exact: { type: "boolean", default: false },
        dryRun: { type: "boolean", default: false },
        agent: { type: "string" },
        sessionKey: { type: "string" },
        sessionId: { type: "string" },
        to: { type: "string" },
        model: { type: "string" },
        deliver: { type: "boolean", default: false },
        local: { type: "boolean", default: false },
      },
      required: ["text"],
    },
  },
  {
    name: "probe_openclaw_cli",
    description: "Check OpenClaw CLI availability and inspect status/agent/session metadata.",
    inputSchema: {
      type: "object",
      properties: {},
    },
  },
];

async function loadConfig() {
  return JSON.parse(await readFile(defaultConfigPath, "utf8"));
}

function normalizeOpenClawInstruction(text) {
  const raw = String(text ?? "").trim();
  if (!raw) return raw;
  const prefixes = [
    /^请?\s*让\s*openclaw\s*/i,
    /^请?\s*让\s*OpenClaw\s*/i,
    /^请?\s*帮我\s*让\s*openclaw\s*/i,
    /^请?\s*叫\s*openclaw\s*/i,
    /^openclaw\s*[:,，：]?\s*/i,
  ];
  let normalized = raw;
  for (const prefix of prefixes) normalized = normalized.replace(prefix, "");
  return normalized.trim() || raw;
}

function runCommand(command, args, options = {}) {
  return new Promise((resolve, reject) => {
    const child = spawn(command, args, {
      cwd: rootDir,
      windowsHide: true,
      stdio: ["ignore", "pipe", "pipe"],
      ...options,
    });
    let stdout = "";
    let stderr = "";
    child.stdout.on("data", (chunk) => (stdout += chunk.toString("utf8")));
    child.stderr.on("data", (chunk) => (stderr += chunk.toString("utf8")));
    child.on("error", reject);
    child.on("close", (code) => {
      if (code === 0) return resolve({ stdout, stderr });
      const err = new Error(stderr.trim() || stdout.trim() || `${command} exited with ${code}`);
      err.code = code;
      err.stdout = stdout;
      err.stderr = stderr;
      reject(err);
    });
  });
}

function buildAgentArgs(config, args, message) {
  const cliArgs = ["agent", "--message", message];
  const effective = {
    agent: args.agent ?? config.defaultAgent,
    sessionKey: args.sessionKey ?? config.defaultSessionKey,
    sessionId: args.sessionId ?? config.defaultSessionId,
    to: args.to ?? config.defaultTo,
    model: args.model ?? config.defaultModel,
  };

  if (effective.agent) cliArgs.push("--agent", String(effective.agent));
  if (effective.sessionKey) cliArgs.push("--session-key", String(effective.sessionKey));
  if (effective.sessionId) cliArgs.push("--session-id", String(effective.sessionId));
  if (effective.to) cliArgs.push("--to", String(effective.to));
  if (effective.model) cliArgs.push("--model", String(effective.model));
  if (args.deliver ?? config.defaultDeliver) cliArgs.push("--deliver");
  if (args.local ?? config.defaultLocal) cliArgs.push("--local");
  cliArgs.push("--json");
  return cliArgs;
}

const server = new Server(
  { name: "openclaw-relay-mcp", version: "0.2.0" },
  { capabilities: { tools: {} } },
);

server.setRequestHandler(ListToolsRequestSchema, async () => ({ tools }));

server.setRequestHandler(CallToolRequestSchema, async (request) => {
  const { name, arguments: args = {} } = request.params;
  const config = await loadConfig();

  if (name === "probe_openclaw_cli") {
    const status = await runCommand("openclaw", ["status"]);
    const agents = await runCommand("openclaw", ["agents", "list"]);
    const sessions = await runCommand("openclaw", ["sessions", "list", "--json"]);
    return {
      content: [
        {
          type: "text",
          text: [
            "=== openclaw status ===",
            status.stdout.trim(),
            "",
            "=== openclaw agents list ===",
            agents.stdout.trim(),
            "",
            "=== openclaw sessions list ===",
            sessions.stdout.trim(),
          ].join("\n"),
        },
      ],
    };
  }

  if (name === "send_openclaw_message") {
    const text = String(args.text ?? "").trim();
    if (!text) {
      throw new Error("text is required");
    }

    const message = args.exact ? text : normalizeOpenClawInstruction(text);
    if (args.dryRun) {
      return {
        content: [{ type: "text", text: `Dry run: would call openclaw agent with message: ${message}` }],
      };
    }

    const cliArgs = buildAgentArgs(config, args, message);
    const result = await runCommand("openclaw", cliArgs);
    const output = result.stdout.trim() || result.stderr.trim() || "OpenClaw command completed.";
    return {
      content: [
        {
          type: "text",
          text: `Sent to OpenClaw via CLI: ${message}\n\n${output}`,
        },
      ],
    };
  }

  throw new Error(`Unknown tool: ${name}`);
});

await server.connect(new StdioServerTransport());
