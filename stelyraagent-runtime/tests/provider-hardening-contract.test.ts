import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stelyraAgentSystemPrompt } from '../src/providers/agent-system-prompt.ts';

test('final answer guidance follows requested detail and permits Markdown inside answer', () => {
  assert.doesNotMatch(stelyraAgentSystemPrompt, /Keep the answer concise/i);
  assert.match(stelyraAgentSystemPrompt, /match the requested level of detail/i);
  assert.match(stelyraAgentSystemPrompt, /Markdown syntax only inside output\.answer/i);
  assert.match(stelyraAgentSystemPrompt, /continuation|continue|继续/i);
  assert.match(stelyraAgentSystemPrompt, /preserve.*scope|scope.*preserv/i);
});

test('provider prompt tells the model to select lunar return with the structured capability id', () => {
  assert.match(stelyraAgentSystemPrompt, /you\.lunar_return/);
  assert.match(stelyraAgentSystemPrompt, /Lunar Return|月亮回归/i);
  assert.match(stelyraAgentSystemPrompt, /capability id/i);
});

test('all OpenAI-compatible providers apply the configured AI SDK timeout to every model call', () => {
  const source = readFileSync(new URL('../src/providers/openai-compatible-agent-provider.ts', import.meta.url), 'utf8');
  assert.match(source, /timeoutMs/);
  assert.match(source, /timeout:\s*this\.timeoutMs/);
});

test('all OpenAI-compatible providers forward only the server-selected reasoning effort', () => {
  const source = readFileSync(new URL('../src/providers/openai-compatible-agent-provider.ts', import.meta.url), 'utf8');
  assert.match(source, /providerOptions/);
  assert.match(source, /reasoningEffort/);
});

test('runtime validates production secrets before creating database or provider services', () => {
  const source = readFileSync(new URL('../src/index.ts', import.meta.url), 'utf8');
  const validation = source.indexOf('assertProductionEnvironment(process.env)');
  const database = source.indexOf('createDatabase(');
  assert.ok(validation >= 0, 'production environment validation missing');
  assert.ok(database >= 0, 'database creation missing');
  assert.ok(validation < database, 'production environment must be validated before service startup');
  assert.match(source, /providerTimeoutMs/);
});
