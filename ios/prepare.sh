set -eu
cd "$(dirname "$0")/.."
BASE_PATH=/ npm run build -- --outDir ios/web --emptyOutDir
node --input-type=module <<'JS'
import fs from 'node:fs'
import ts from 'typescript'
const src = fs.readFileSync('src/services/page-capture.ts','utf8')
const code = src.slice(src.indexOf('function captureOpenCookpadPage'),src.indexOf('/** Apple Shortcuts'))
if (!code.endsWith('}\n\n')) throw Error('Check capture function')
const js = ts.transpile(code,{target:ts.ScriptTarget.ES2020})
fs.writeFileSync('ios/capture.js','JSON.stringify(('+js.trim()+')())')
JS
cp tests/fixtures/cookpad-ingredients.html ios/sample.html
