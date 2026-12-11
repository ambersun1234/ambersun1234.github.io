---
title: DevOps - 前端測試你該懂的方法論
date: 2026-12-11
categories: [devops]
description: 前端的測試要怎麼做？ E2E 會不會有點太重？ Component Testing 是不是一個好方法？ 在本文我會分享我對這些主題的 insight，以及你該如何正確的使用各種測試方法
tags: [unit test, integration test, e2e testing, e2e, playwright, selenium, visual regression testing, component testing, semantic first, data-testid, web accessibility]
math: true
---

# What Testing Means to Frontend
測試這議題我們已經很熟了，對於後端來說，寫 `unit test` 可以保證資料流程是正確的\
`integration test` 則可以保證在真實的環境下，你的程式邏輯以及寫入的資料是正確的

> 可參考 [DevOps - 單元測試 Unit Test \| Shawn Hsu](../../devops/devops-unit-test) 以及 [DevOps - 整合測試 Integration Test \| Shawn Hsu](../../devops/devops-integration-test)

對於前端來說，測試的意義可能就有些許不同\
當然，前端程式碼裡面也會有資料邏輯，那當然這部份用 `unit test` 是正確的選擇\
不過我想，畫面對於前端來說重要性會更大

# E2E Testing
既然畫面重要，那測試的部份就很明白\
就是把前端跑起來，看畫面正不正確

這就是屬於 `End to End` 測試的範疇，常見的方法就是用 headless 的瀏覽器把你的網頁跑起來(比如說 [Playwright](https://playwright.tw/) 或 [Selenium](https://www.selenium.dev/))\
你可以透過這種方式去驗證 "流程" 的正確性，比如說
1. 使用者登入
2. 使用者點選右上角設定
3. 使用者進到設定頁面
4. 使用者成功更改了密碼

> 早期的爬蟲基本上都是這樣做的，所以他可以拿來測試也可以拿來當自動化搶票程式

如此一來你就能夠確定，這樣的流程是正確無誤的

> 而在如今的 AI 時代，headless 瀏覽器去驗證這件事也是很常被拿來用的，當作證據這樣\
> 我自己是拿 headless recording 當作是 AI 自己的驗證，我同時還會要求用全螢幕錄影完全撇除造假的可能性

E2E 可以給你很直接的證據，缺點是他自己的速度很慢\
比如說我自己有一個工具 [iAnalyzer](https://github.com/ambersun1234/iAnalyzer) 是檢查網頁上所有 *<img>* 是不是有正確 render 的一個 CI\
他執行一次大約都是需要 30 分鐘左右

## Visual Regression Testing
有些測試可能是要專注在 "畫面正確性" 上面\
可能就是怕說你改程式碼改一改，欸怎麼原本在右上角的通知稍微偏移了幾個 pixel 這樣

所以 `Visual Regression Testing` 就是在處理這部份\
你要怎麼確保畫面的元件都在他該在的地方？ 就是截圖比對\
只要他跟截圖長的不一樣，測試就是失敗

優點是，只要偏差哪怕只有一個 pixel，就會失敗\
缺點也是，搞不好你只是改了一個文字，你忘記去更新比對的資料他就會報錯\
所以這種方法通常只適用於不太會改變的畫面上

# Component Testing
`Component Testing` 專注於一個 standalone 以及 self-contained 的一小塊系統\
跟 [E2E Testing](#e2e-testing) 有點類似，不過他看的是單一系統如 註冊系統、付款系統 等等他自己的狀態是不是正確的

更具體一點來說就是\
假設我給你一個非法的 input, 你的 submit 按鈕應該要 disabled 不能讓我點下去\
本質上就是測試不同的輸入輸出下，你的 UI 該怎麼去反應

## Semantic First
所以要這樣測試的前提下，就是把一小塊系統 render 出來然後實際的去點點看這樣\
通常會用類似 `screen.getByRole('button', { name: '送出' })` 這樣去找到目標\
執行操作之後再去看其他 element 的反應有沒有符合預期

這種方式叫做語意優先(i.e. `Semantic First`)\
我們人眼也是去找 `名字是 "送出" 的 "按鈕"`

### data-testid
不過有時候 [Semantic First](#semantic-first) 你可能很難去做這樣子的定位(比如說 CSS selector 一直變，或是 id, class 一直調整，你就要一直改測試程式)\
所以有的人會用所謂的 **data-testid** 去協助定位

```html
<button type="button" data-testid="submit-order-btn">
  送出訂單
</button>

<input type="text" data-testid="coupon-code-input" />

<div data-testid="final-price">${finalPrice}</div>
```

使用 **data-testid** 的好處是
+ 維護壓力小，他不會隨著重構而隨意改變
+ 不會對 UI 或任何行為造成任何影響
+ 不論你用哪一種框架都可以無痛使用

### Web Accessibility
可是有些人其實會擔心 [data-testid](#data-testid) 這種測試方式會有一些隱憂\
其中一個是你應該要去模擬使用者的行為，而 [Semantic First](#semantic-first) 的方式正好符合這種邏輯\
相比之下 [data-testid](#data-testid) 因為是你主動加上去 specifically for test 的，就不符合

另一個擔憂的點是所謂的 `無障礙網頁設計`\
所謂無障礙指的是讓比如說視障者也能夠順利的使用網頁的一種設計規範\
他要求你用標準的 `<button> <label>` 等等去設計，而不是用 `<div onClick="">` 這種\
這樣他們使用起來就會不知道該如何操作

這跟測試有什麼關係？\
如果你用 [Semantic First](#semantic-first) 因為他是用 `getByRole` 所以如果你沒寫好，他抓不到\
就能間接證明說你無障礙沒寫好

反觀 [data-testid](#data-testid) 因為他只要能抓到那個 attribute 就會動，他根本不會管無障礙

# Flow Matters
你會發現 [Component Testing](#component-testing) 其實也是在測試元件內部的流程\
但對於使用者來說，完整的流程才是最重要的，單個元件內部流程其實重要度沒有那麼高

與其維護這樣一套系統，倒不如把 [E2E Testing](#e2e-testing) 做好也能達到同樣的效果\
慢是慢了點，不過他是串接真實系統，相比於 [Component Testing](#component-testing) 來說可靠性會更高

# Conclusion
至於說你要用哪種測試，當然取決於團隊\
不過這邊還是給你個 guideline

||[E2E Testing](#e2e-testing)|[Visual Regression Testing](#visual-regression-testing)|[Component Testing](#component-testing)|
|:--|:--:|:--:|:--:|
|Speed|slow|slow|fast|
|Purpose|完整 flow|頁面改動|局部元件 flow|
|Mock|:x:|:x:|:heavy_check_mark:|
|Maintenance|high|medium|medium|

# References
+ [What is Component Testing: Complete UI Guide (2026)](https://www.browserstack.com/guide/what-is-component-testing)
+ [Data-testid Attribute for Automation Testing: Why it is Important?](https://medium.com/@info_79425/data-testid-attribute-for-automation-testing-why-it-is-important-1ea3633505a5)
