import { readdirSync, existsSync } from 'node:fs';
import { homedir } from 'node:os';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';

const extensions = join(homedir(), '.vscode', 'extensions');
const server = process.env.BC_INTELLIGENCE_DIR || readdirSync(extensions)
    .filter(name => /^jeremyvyska\.bc-code-intelligence-\d/.test(name))
    .sort((a,b) => b.localeCompare(a, 'en', {numeric: true}))
    .map(name => join(extensions, name, 'bc-code-intelligence-mcp'))
    .find(dir => existsSync(join(dir, 'dist', 'index.js')));
if (!server) throw new Error('Install BC Code Intelligence or set BC_INTELLIGENCE_DIR.');
const sdk = file => import(pathToFileURL(join(server, 'node_modules', '@modelcontextprotocol', 'sdk', 'dist', 'esm', 'client', file)).href);
const { Client } = await sdk('index.js');
const { StdioClientTransport } = await sdk('stdio.js');
const client = new Client({name: 'al-review', version: '1.0.0'});
try {
    await client.connect(new StdioClientTransport({command: process.execPath, args: [join(server, 'dist', 'index.js')], stderr: 'ignore'}));
    const { tools } = await client.listTools();
    for (const name of ['set_workspace_info', 'ask_bc_expert', 'workflow_list', 'workflow_start']) {
        if (!tools.some(tool => tool.name === name)) throw new Error('Missing MCP tool ' + name);
    }
    async function call(name, args) {
        const result = await client.callTool({name, arguments: args});
        if (result.isError || result.content?.some(item => /"error"\s*:|Server Not Yet Initialized/i.test(item.text)) || !result.content?.length) throw new Error(name + ' failed: ' + JSON.stringify(result.content));
        const text = result.content.map(item => item.text).join('\n');
        if (name === 'set_workspace_info' && JSON.parse(text).success !== true) throw new Error('Workspace unavailable');
        if (name === 'ask_bc_expert' && !/Roger Reviewer/i.test(text)) throw new Error('Roger unavailable');
        if (name === 'workflow_list' && !JSON.parse(text).available_workflows.some(w => w.workflow_type === 'code-review')) throw new Error('Code review workflow unavailable');
        if (name === 'workflow_start') {
            const session = JSON.parse(text);
            if (session.success === false || session.status !== 'in_progress' ||
                session.workflow_type !== 'code-review' ||
                typeof session.session_id !== 'string' || !session.session_id.trim())
                throw new Error('Code review workflow failed to start');
        }
        console.log(name, text);
    }
    await call('set_workspace_info', {workspace_root: process.cwd(), available_mcps: []});
    await call('ask_bc_expert', {question: 'Give Roger Reviewer AL review criteria for changed lines only. Read-only review.', preferred_specialist: 'roger-reviewer'});
    await call('workflow_list', {});
    await call('workflow_start', {workflow_type: 'code-review'});
} finally {
    await client.close();
}
