---
title: 淺談 Polling, Long Polling 以及其他即時通訊方法論
date: 2024-01-18
description: 即時通訊是一個很有趣的議題，本文將會介紹 Polling, Long Polling 以及 WebSocket 的各個特性，並且會分析他們的優缺點
categories: [random]
tags: [polling, long polling, webhook, webrtc, websocket, tcp, file descriptor, socket, sse, http, server side event]
math: true
---

# Polling
polling 輪詢是最為簡單的一種作法\
其核心概念為定時的發出 request 確認

> 又名 short polling

<img src="https://miro.medium.com/v2/resize:fit:828/format:webp/1*YiWBVCm1Ge7LklMsOcZi2g.png" width="50%">

> ref: [HTTP Short vs Long Polling vs WebSockets vs SSE](https://medium.com/techieahead/http-short-vs-long-polling-vs-websockets-vs-sse-8d9e962b2ba8)

舉例來說每隔 1 分鐘，client 送 request 到 server 詢問目前的狀態\
polling 的實作非常的簡單，從上圖你應該可以想像的出來他是怎麼工作的

> 其實你現在在使用的電腦鍵盤，也是使用 polling 的機制的\
> 早期 PS/2 的鍵盤則是使用 interrupt 的方式(中斷) 觸發訊號給 OS\
> 可以參考 [What Is Keyboard Polling Rate and How Much Does It Matter?](https://www.makeuseof.com/what-is-keyboard-polling-rate-and-how-much-does-it-matter/)

# Long Polling
<img src="https://miro.medium.com/v2/resize:fit:828/format:webp/1*JyLiDASqEXBs3ZjvldUrEQ.png" width="50%">

> ref: [HTTP Short vs Long Polling vs WebSockets vs SSE](https://medium.com/techieahead/http-short-vs-long-polling-vs-websockets-vs-sse-8d9e962b2ba8)

Long Polling 跟 [Polling](#polling) 很像\
但不太一樣\
同樣都是每隔一段時間發 request 到 server\
但是差別在於 server 這邊可以選擇要不要馬上回復\
而判斷的標準是 `狀態有沒有改變`\
舉一個例子可能比較好理解

以我們在使用的社群媒體如 [Facebook](https://facebook.com), [Line](https://line.me/tw/) 等等的\
通知這個東西，是可以使用 [Long Polling](#long-polling) 實作的\
是不是每當有人按讚你的貼文，回覆你的留言的時候\
你就會收到一個通知

假設 Long Polling 的 timeout 設定成 1 分鐘\
那麼用人類的話來說，Long Polling 可以簡化成這句話\
`請告訴我，在接下來的 1 分鐘內，有沒有新的通知`\
因此，會有兩個狀況
1. 如果 1 分鐘內有新的通知，就馬上告訴 client
2. 如果超過 1 分鐘，沒有任何新的通知，則告訴 client 沒有新的通知

發現了嗎？\
server 會在給定的時間內 **hold 住** connection\
直到新的狀態出現\
寫成 code 大概會長這樣
```js
// client
notifications = get('/notifications/me')

// server
while (timeout !== 0) {
    // wait for 1 second
    haveNewNotifications = db.getUserNotificationsCount()
    if (haveNewNotifications) {
        return db.getUserNotifications()
    }
}
```

> Long Polling 的實作不需要管 client 多久 call 一次\
> timeout 是設定 server 要 hold 住 connection 多長的時間

## Compare with Polling
考慮以下例子

假設我用 [Polling](#polling), client 每隔 5 秒詢問一次\
跟使用 [Long Polling](#long-polling), client 每隔 1 秒問一次，然後 server timeout 為 5 秒\
這兩種方法是不是結果都一樣？

這樣是不是看起來改用 [Long Polling](#long-polling) 並沒有任何好處\
當然不是\
差別在於，假設 5 秒內只有一筆資料
+ [Polling](#polling) 會有 5 次 API Call
+ [Long Polling](#long-polling) 只會有 1 次 API Call

可以看到，[Polling](#polling) 的 Overhead 就會比較高了

> 使用 [Long Polling](#long-polling) 一樣會有握手的情況發生\
> 但這個次數相對 [Polling](#polling) 來說是減少的

當然這一切取決於 client 要如何呼叫 server\
如果 client 仍然每隔 1 秒就問一次 server, 那麼確實使用 [Long Polling](#long-polling) 並不會帶來任何好處\
因為你呼叫的次數還是那麼多(兩種方法都是 5 次 API Call)，它並不會減少

# Server Side Event
如果我要的只是被動的接受資料的推送呢？ 與其讓 Client 每隔一段時間去詢問(比如說 [Polling](#polling) 以及 [Long Polling](#long-polling))\
不如讓 Server 主動推送消息

`Server Side Event(SSE)` 就是一種這樣的機制\
他主要解決的是，建立一次連線，被動的接受 *Server 到 Client* 的 event stream\
這個機制是建立在 HTTP 標準的協議之上，所以實作上其實並不困難

舉個例子來說，我之前有碰過一個需求是\
假設專案被強制停權，正在該專案上操作的使用者需要即時收到通知，並鎖定功能\
你說用 [Long Polling](#long-polling) 當然也是可，不過這種其實是 SSE 更適合\
因為你只需要去聽 "專案的啟用狀態"，然後在根據他去做相對應的邏輯操作

## How to Write SSE
> to be continued

# WebSocket
> to be continued

## Websocket Overhead
[WebSocket](#websocket) 一旦連線建立，就會一直維持住\
在這一方面可謂完美的解決了 [Polling](#polling) 以及 [Long Polling](#long-polling) 建立連線的巨大成本帶來的 overhead\
看似完美的解決方案，但是它會遇到另一個問題，file descriptor 數量限制

> 有關 socket 的介紹可參考 [重新認識網路 - 從基礎開始 \| Shawn Hsu](../../network/network-basics#socket)

我的電腦，預設 file descriptor 上限數量為 `1024`\
也就是說一個 process 的 file descriptor 上限就那麼多\
回到我們原本的主題，[WebSocket](#websocket) 會維持住 internet connection 對吧\
是不是代表，你的伺服器在一定時間下，預設 WebSocket 連線數量就只能這麼多\
想當然你沒有辦法一直無限開大機器對吧

所以通常實務上會使用其他方法

# References
+ [Why are TCP/IP sockets considered "open files"?](https://unix.stackexchange.com/questions/157351/why-are-tcp-ip-sockets-considered-open-files)
+ [Is socket creation-deletion very expensive process?](https://stackoverflow.com/questions/14051984/is-socket-creation-deletion-very-expensive-process)
+ [HTTP Short vs Long Polling vs WebSockets vs SSE](https://medium.com/techieahead/http-short-vs-long-polling-vs-websockets-vs-sse-8d9e962b2ba8)
+ [Socket and file descriptors](https://stackoverflow.com/questions/13378035/socket-and-file-descriptors)
