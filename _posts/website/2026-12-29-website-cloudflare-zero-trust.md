---
title: 網頁程式設計三兩事 - 你的網站想放在公網，又不想給別人用？
date: 2026-12-29
categories: [website]
description: 本文利用 Cloudflare Access Control 與 Cloudflare Tunnel 打造一個專屬於你的私人網站
tags: [cloudflare, zero trust, access control, tunnel, docker, container, port, expose, one time pin]
math: true
---

# Public Website Just for You
你可曾想過，擁有一個只有自己能存取的網站\
並且他是放在公開網路上面的？

想想會覺得這兩件事情是互斥的\
傳統上來說你可能需要自己去做登入驗證系統，不過這很麻煩\
現在各種 AI Agent 滿網路上的到處找漏洞攻打你的系統\
不論是你沒寫好，還是你用的套件沒寫好\
對你來說都是災難

開發者的好朋友 **Cloudflare** 有一種東西叫做 [Cloudflare Zero Trust](#cloudflare-zero-trust)\
簡單的把他掛上去你的網站，就能夠輕易達成 `放在公網 只給你自己用` 的效果

# Zero Trust
> 任何交易、個體與身分在獲得信任並持續維持信任之前，全都不可信任\
> ref: [何謂零信任？](https://www.trendmicro.com/zh_tw/what-is/what-is-zero-trust.html)

在以前我們常常會認為，比如說，在區域網路內連線的人都是信任過的\
某某 ip 區間的連線都是自己人\
這樣的假設在現今的環境下已經是過時的了

對吧？ 你怎麼能確定來的人都是好人？\
所以其實 `零信任` 這件事情就是，你要先獲得信任

具體來講要怎麼做？其實沒有一個標準\
不過你大概可以想到一些作法，比如說取得一次性密碼之類的\
通過認證就可以證明你是受信任的，於是放行

# Cloudflare Zero Trust
`Cloudflare Zero Trust` 是一個平台，裡面有很多的工具\
但對於我們來說，只有 [Cloudflare Access Control](#cloudflare-access-control) 以及 [Cloudflare Tunnel](#cloudflare-tunnel) 是重要的

+ [Cloudflare Access Control](#cloudflare-access-control) 是負責做 [Zero Trust](#zero-trust) 的
+ [Cloudflare Tunnel](#cloudflare-tunnel) 這個是可以讓你不用 expose public port 也能連線的方法

在你開始之前，先去註冊 Cloudflare One 帳號\
免費額度很高不用擔心

## Cloudflare Access Control
![](/assets/img/posts/cloudflare-access-control1.png)

新增一個 `self-host` 的 application

![](/assets/img/posts/cloudflare-access-control2.png)

設定哪個 hostname 需要套用 `only-me` 的 policy

> 可參考 [Only-me Policy](#only-me-policy)

![](/assets/img/posts/cloudflare-access-control3.png)

設定你要 control 的網址或 ip 是啥(注意到他寫 **private ip**，意思是如果要設定 ip 他可不是設計拿來給你對外讓別人 try 的)\
Zero Trust 該怎麼驗證，以我的例子我是用 One-time PIN

> 需要先參考 [Enable One-time PIN](#enable-one-time-pin) 開啟，不然選單你會看不到 `One-time PIN` 的選項

![](/assets/img/posts/cloudflare-access-control4.png)

這樣就好了

然後登入你可以看到

![](/assets/img/posts/cloudflare-tdomain4.png)

這邊也可以稍微調整，可參考 [Team Domain](#team-domain)\
改好的結果是

![](/assets/img/posts/cloudflare-tdomain5.png)

### Team Domain
可以在 `Zero Trust` :arrow_right: `Settings` 裡面改

![](/assets/img/posts/cloudflare-tdomain1.png)

![](/assets/img/posts/cloudflare-tdomain2.png)

除了這邊要改，他還有跟你說 *Access Login Page* 也要改\
在 `Zero Trust` :arrow_right: `Reusable components` :arrow_right: `Custom Pages` 裡面改

![](/assets/img/posts/cloudflare-tdomain3.png)

### Only-me Policy
![](/assets/img/posts/cloudflare-policy1.png)

一樣新增 policy

![](/assets/img/posts/cloudflare-policy2.png)

左邊填寫規則，簡單點的可以像一樣\
只允許自己的 email 進行登入，就寫說 email address 等於你設定的數值就允許這樣

### Enable One-time PIN
這個啟用的地點很隱密，要稍微仔細找一下\
在 `Zero Trust` :arrow_right: `Integrations` :arrow_right: `Identify providers`

![](/assets/img/posts/cloudflare-1-pin1.png)

然後右上角加一下就有了

## Cloudflare Tunnel
[Cloudflare Access Control](#cloudflare-access-control) 解決了 Zero Trust\
可是他還是在網路上公開的，所以可以選擇搭配 Tunnel

### Create
![](/assets/img/posts/cloudflare-tunnel1.png)

![](/assets/img/posts/cloudflare-tunnel2.png)

根據你自己的主機選擇相對應的安裝指令(這邊是要跑兩個指令哦不要看錯)
![](/assets/img/posts/cloudflare-tunnel3.png)

### Edit Route
![](/assets/img/posts/cloudflare-tunnel4.png)

這裡的 `http://localhost:8080` 是我把 docker 的服務開到主機上面\
然後這個頁面就是設定好哪些要走 tunnel 這樣

另外要額外注意的是，你需要手動新增 CNAME record\
數值是你的 domain，以我的例子來說是 `me.ambersuncreates.com`\
然後要到 `<tunnel_id>.cfargotunnel.com`

![](/assets/img/posts/cloudflare-tunnel5.png)

像這樣，就開好了

# References
+ [Zero Trust 安全性 \| 什麼是 Zero Trust 網路？](https://www.cloudflare.com/zh-tw/learning/security/glossary/what-is-zero-trust/)
+ [何謂零信任？](https://www.trendmicro.com/zh_tw/what-is/what-is-zero-trust.html)
