import test from 'node:test';
import assert from 'node:assert/strict';
import { loadModelPolicies } from '../src/policy/model-catalog.ts';
import { assertProductionEnvironment } from '../src/config/runtime-config.ts';

const openRouterCatalog = JSON.stringify([{
  id: 'reasoning', label: 'Deep Analysis', provider: 'openrouter', providerModel: 'vendor/model',
  creditsRequired: 2, maxInputTokens: 64000, maxOutputTokens: 6000,
  maxToolRounds: 2, evidenceTargetTokens: 20000, maxProviderCost: 0.2,
  inputCostPerMillion: 1, outputCostPerMillion: 4,
  enabled: true, agentEligible: true,
}]);

test('model policies load from server configuration and never expose arbitrary models', () => {
  const policies = loadModelPolicies({ MODEL_CATALOG_JSON: openRouterCatalog });
  assert.equal(policies.length, 1);
  assert.equal(policies[0]?.id, 'reasoning');
  assert.equal(policies[0]?.providerModel, 'vendor/model');
});

test('model policy carries the server-selected provider model and reasoning effort', () => {
  const policies = loadModelPolicies({ MODEL_CATALOG_JSON: JSON.stringify([{
    id: 'standard', label: 'Standard', provider: 'deepseek', providerModel: 'deepseek-v4-flash', reasoningEffort: 'low',
    creditsRequired: 1, maxInputTokens: 32000, maxOutputTokens: 4096,
    maxToolRounds: 2, evidenceTargetTokens: 16000, maxProviderCost: 0.05,
    inputCostPerMillion: 1, outputCostPerMillion: 4, enabled: true, agentEligible: true,
  }]) });
  assert.equal(policies[0]?.providerModel, 'deepseek-v4-flash');
  assert.equal(policies[0]?.reasoningEffort, 'low');
});

test('empty catalog uses the explicit DeepSeek model environment or the Flash fallback', () => {
  const configured = loadModelPolicies({ DEEPSEEK_MODEL: 'deepseek-v4-flash' });
  assert.equal(configured[0]?.providerModel, 'deepseek-v4-flash');
  assert.equal(loadModelPolicies({})[0]?.providerModel, 'deepseek-v4-flash');
  assert.equal(loadModelPolicies({})[0]?.reasoningEffort, undefined);
});

test('production may be OpenRouter-only when the enabled model catalog uses only OpenRouter', () => {
  assert.doesNotThrow(() => assertProductionEnvironment({
    NODE_ENV: 'production',
    APPLE_CLIENT_ID: 'com.xiaoguiwk.stelyraagent',
    APPLE_CLIENT_SECRET: 'secret',
    DATA_ENCRYPTION_KEY: '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
    OPENROUTER_API_KEY: 'router-key',
    MODEL_CATALOG_JSON: openRouterCatalog,
    ADMIN_USERNAME: 'admin', ADMIN_PASSWORD: 'strong-password',
    APP_STORE_BUNDLE_ID: 'com.xiaoguiwk.stelyraagent',
    APPLE_ROOT_CA_PATHS: '/run/secrets/apple/AppleRootCA-G3.cer',
    IAP_PRODUCT_CREDITS_JSON: '{"com.xiaoguiwk.stelyraagent.credits10":10}',
  }));
});

test('production fails closed when an enabled provider in model catalog has no server key', () => {
  assert.throws(() => assertProductionEnvironment({
    NODE_ENV: 'production',
    APPLE_CLIENT_ID: 'com.xiaoguiwk.stelyraagent',
    APPLE_CLIENT_SECRET: 'secret',
    DATA_ENCRYPTION_KEY: '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
    MODEL_CATALOG_JSON: openRouterCatalog,
    ADMIN_USERNAME: 'admin', ADMIN_PASSWORD: 'strong-password',
    APP_STORE_BUNDLE_ID: 'com.xiaoguiwk.stelyraagent',
    APPLE_ROOT_CA_PATHS: '/run/secrets/apple/AppleRootCA-G3.cer',
    IAP_PRODUCT_CREDITS_JSON: '{"com.xiaoguiwk.stelyraagent.credits10":10}',
  }), /OPENROUTER_API_KEY/);
});
