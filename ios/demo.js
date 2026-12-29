(async () => {
  const delay = ms => new Promise(resolve => setTimeout(resolve, ms))
  async function click(label) {
    for (let i=0; i<60; i++) {
      const button = [...document.querySelectorAll('button')].find(b=>b.textContent.trim().startsWith(label))
      if (button) { button.click(); await delay(350); return }
      await delay(200)
    }
    throw Error(label)
  }
  await click('レシピ')
  await delay(3500)
  await click('レシピを取り込む')
  const input = document.querySelector('input[type=url]')
  Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value').set.call(input,'https://cookpad.com/jp/recipes/999000001')
  input.dispatchEvent(new Event('input',{bubbles:true}))
  await delay(4000)
  await click('アプリ内で開く')
})()
