const { defineConfig } = require('eslint/config');
const eslintJs = require('@eslint/js');
const jestPlugin = require('eslint-plugin-jest');
const auraConfig = require('@salesforce/eslint-plugin-aura');
const lwcConfig = require('@salesforce/eslint-config-lwc/recommended');
const globals = require('globals');

module.exports = defineConfig([
    // Auraコンポーネント向けの標準設定
    {
        files: ['**/aura/**/*.js'],
        extends: [...auraConfig.configs.recommended, ...auraConfig.configs.locker]
    },

    // LWC実装向けの標準設定
    {
        files: ['**/lwc/**/*.js'],
        extends: [lwcConfig]
    },

    // LWC Jestテスト向けの上書き設定
    {
        files: ['**/lwc/**/*.test.js'],
        extends: [lwcConfig],
        rules: {
            '@lwc/lwc/no-unexpected-wire-adapter-usages': 'off'
        },
        languageOptions: {
            globals: {
                ...globals.node
            }
        }
    },

    // Jest共通モックとテストユーティリティ向けの設定
    {
        files: ['force-app/test/**/*.js'],
        languageOptions: {
            sourceType: 'module',
            ecmaVersion: 'latest',
            globals: {
                ...globals.node,
                ...globals.es2021,
                ...jestPlugin.environments.globals.globals
            }
        },
        plugins: {
            eslintJs
        },
        extends: [lwcConfig, 'eslintJs/recommended']
    },

    // リポジトリ運用Node.jsスクリプト向けの標準設定
    {
        files: ['scripts/**/*.js'],
        languageOptions: {
            ecmaVersion: 'latest',
            globals: {
                ...globals.node
            },
            sourceType: 'commonjs'
        },
        rules: {
            ...eslintJs.configs.recommended.rules
        }
    }
]);
