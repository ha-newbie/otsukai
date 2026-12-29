import { test, expect } from '@playwright/test';
import { readFile } from 'node:fs/promises';

test('iOS同梱画面の材料確認と保存', async ({page, context}) => {
  const source = await context.newPage();
  const url = 'https://cookpad.com/jp/recipes/999000001';
  await source.route('**/*', route => route.request().url() === url ?
    route.fulfill({path:'ios/sample-source.html',contentType:'text/html; charset=utf-8'}) : route.abort());
  await source.goto(url);
  const code = await readFile('ios/capture.js','utf8');
  const payload = await source.evaluate(script => window.eval(script) as string, code);
  await page.addInitScript(data => {
    Object.defineProperty(window,'webkit',{value:{ messageHandlers:{ingredients:{postMessage:async()=>data}} }});
  },payload);
  await page.goto('/');
  await page.getByRole('navigation').getByText('レシピ').click();
  await page.getByText('レシピを取り込む →').click();
  await page.getByLabel('元レシピのURL').fill(url);
  await page.screenshot({path:'entry.jpg',quality:85,scale:'css'});
  await page.getByText('アプリ内で開く').click();
  await expect(page.getByLabel('料理名',{exact:true})).toHaveValue('にんじんの炊き込みご飯');
  await page.screenshot({path:'review.jpg',quality:85,scale:'css'});
  await page.getByText('この内容で保存する').click();
  await expect(page.getByRole('dialog')).toBeHidden();
  await page.reload();
  await page.getByRole('navigation').getByText('レシピ').click();
  await expect(page.getByRole('heading',{name:'にんじんの炊き込みご飯'})).toBeVisible();
  await page.screenshot({path:'saved.jpg',quality:85,scale:'css'});
});
