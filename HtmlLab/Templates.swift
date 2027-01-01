//
//  Templates.swift
//  HtmlLab
//
//  内置示例模板（都是完整的单文件 HTML）。
//

import Foundation

struct HTMLTemplate: Identifiable {
    let id = UUID()
    let name: String
    let subtitle: String
    let icon: String
    let code: String
}

enum Templates {

    static let all: [HTMLTemplate] = [
        HTMLTemplate(name: "待办清单", subtitle: "带 localStorage 的小工具", icon: "checklist", code: todo),
        HTMLTemplate(name: "渐变背景", subtitle: "会呼吸的动态渐变", icon: "sparkles", code: gradient)
    ]

    static let blank = """
    <!DOCTYPE html>
    <html lang="zh-CN">
    <head>
      <meta charset="UTF-8">
      <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
      <title>新页面</title>
      <style>
        * { box-sizing: border-box; -webkit-tap-highlight-color: transparent; }
        body {
          margin: 0;
          min-height: 100vh;
          display: grid;
          place-items: center;
          font-family: -apple-system, BlinkMacSystemFont, "PingFang SC", "Helvetica Neue", sans-serif;
          background: #0f1115;
          color: #f2f4f8;
        }
        .card { text-align: center; padding: 32px; max-width: 420px; }
        h1 { font-size: 30px; font-weight: 700; margin: 0 0 8px; letter-spacing: -0.5px; }
        p { color: #8b93a7; margin: 0; font-size: 15px; line-height: 1.6; }
        button {
          margin-top: 24px;
          padding: 13px 26px;
          border: 0;
          border-radius: 16px;
          background: #5b6cff;
          color: #fff;
          font-size: 15px;
          font-weight: 600;
          transition: transform 0.15s ease, background 0.15s ease;
        }
        button:active { transform: scale(0.96); background: #4757d6; }
      </style>
    </head>
    <body>
      <div class="card">
        <h1>你好，HTML</h1>
        <p>左边改代码，右边实时预览。</p>
        <button onclick="this.textContent = '点了 ' + new Date().toLocaleTimeString()">点我试试</button>
      </div>
      <script>
        console.log('页面加载完成');
      </script>
    </body>
    </html>
    """

    static let todo = """
    <!DOCTYPE html>
    <html lang="zh-CN">
    <head>
      <meta charset="UTF-8">
      <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
      <title>待办清单</title>
      <style>
        * { box-sizing: border-box; -webkit-tap-highlight-color: transparent; }
        body {
          margin: 0;
          min-height: 100vh;
          font-family: -apple-system, BlinkMacSystemFont, "PingFang SC", "Helvetica Neue", sans-serif;
          background: #f5f6fa;
          color: #1d2130;
          padding: 24px 16px 48px;
        }
        .wrap { max-width: 520px; margin: 0 auto; }
        h1 { font-size: 26px; margin: 0 0 4px; letter-spacing: -0.5px; }
        .sub { color: #8a90a2; font-size: 13px; margin-bottom: 20px; }
        .bar { display: flex; gap: 10px; margin-bottom: 16px; }
        input {
          flex: 1;
          border: 0;
          outline: 0;
          padding: 14px 16px;
          border-radius: 14px;
          background: #fff;
          font-size: 15px;
          box-shadow: 0 2px 10px rgba(20, 24, 40, 0.06);
        }
        .add {
          border: 0;
          padding: 0 18px;
          border-radius: 14px;
          background: #5b6cff;
          color: #fff;
          font-size: 15px;
          font-weight: 600;
        }
        .add:active { transform: scale(0.96); }
        ul { list-style: none; padding: 0; margin: 0; display: grid; gap: 10px; }
        li {
          display: flex;
          align-items: center;
          gap: 12px;
          padding: 14px 16px;
          border-radius: 14px;
          background: #fff;
          box-shadow: 0 2px 10px rgba(20, 24, 40, 0.05);
          transition: transform 0.15s ease, opacity 0.15s ease;
        }
        li.done { opacity: 0.5; }
        li.done .txt { text-decoration: line-through; }
        .dot {
          width: 22px; height: 22px;
          border-radius: 50%;
          border: 2px solid #c9cede;
          display: grid; place-items: center;
          flex: none;
          font-size: 12px; color: #fff;
        }
        li.done .dot { background: #5b6cff; border-color: #5b6cff; }
        .txt { flex: 1; font-size: 15px; }
        .del { border: 0; background: none; color: #b5bac9; font-size: 18px; }
        .empty { color: #b5bac9; text-align: center; padding: 32px 0; font-size: 14px; }
      </style>
    </head>
    <body>
      <div class="wrap">
        <h1>今天要做的</h1>
        <div class="sub" id="sub">0 项待办</div>
        <div class="bar">
          <input id="input" placeholder="添加一件小事…" onkeydown="if(event.key==='Enter')add()">
          <button class="add" onclick="add()">添加</button>
        </div>
        <ul id="list"></ul>
      </div>
      <script>
        var items = JSON.parse(localStorage.getItem('todos') || '[]');

        function save() { localStorage.setItem('todos', JSON.stringify(items)); }

        function render() {
          var list = document.getElementById('list');
          list.innerHTML = '';
          var left = 0;
          items.forEach(function (item, index) {
            if (!item.done) left++;
            var li = document.createElement('li');
            if (item.done) li.className = 'done';
            li.innerHTML = '<span class="dot" onclick="toggle(' + index + ')">' + (item.done ? '✓' : '') + '</span>'
              + '<span class="txt">' + item.text.replace(/</g, '&lt;') + '</span>'
              + '<button class="del" onclick="removeItem(' + index + ')">×</button>';
            list.appendChild(li);
          });
          if (items.length === 0) {
            list.innerHTML = '<div class="empty">还没有待办，先写一条吧</div>';
          }
          document.getElementById('sub').textContent = left + ' 项待办';
        }

        function add() {
          var input = document.getElementById('input');
          var text = input.value.trim();
          if (!text) return;
          items.unshift({ text: text, done: false });
          input.value = '';
          save();
          render();
          console.log('添加了待办：' + text);
        }

        function toggle(i) {
          items[i].done = !items[i].done;
          save();
          render();
        }

        function removeItem(i) {
          console.log('删除了：' + items[i].text);
          items.splice(i, 1);
          save();
          render();
        }

        render();
      </script>
    </body>
    </html>
    """

    static let gradient = """
    <!DOCTYPE html>
    <html lang="zh-CN">
    <head>
      <meta charset="UTF-8">
      <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
      <title>渐变背景</title>
      <style>
        * { box-sizing: border-box; }
        html, body { height: 100%; margin: 0; }
        body {
          display: grid;
          place-items: center;
          font-family: -apple-system, BlinkMacSystemFont, "PingFang SC", "Helvetica Neue", sans-serif;
          color: #fff;
          background: linear-gradient(-45deg, #5b6cff, #a855f7, #ec4899, #22d3ee);
          background-size: 400% 400%;
          animation: move 16s ease infinite;
        }
        @keyframes move {
          0% { background-position: 0% 50%; }
          50% { background-position: 100% 50%; }
          100% { background-position: 0% 50%; }
        }
        .glass {
          padding: 36px 40px;
          border-radius: 28px;
          background: rgba(255, 255, 255, 0.16);
          border: 1px solid rgba(255, 255, 255, 0.28);
          backdrop-filter: blur(16px);
          text-align: center;
          animation: float 6s ease-in-out infinite;
        }
        @keyframes float {
          0%, 100% { transform: translateY(0); }
          50% { transform: translateY(-10px); }
        }
        h1 { margin: 0 0 8px; font-size: 28px; letter-spacing: -0.5px; }
        p { margin: 0; opacity: 0.85; font-size: 14px; }
      </style>
    </head>
    <body>
      <div class="glass">
        <h1>Hello, World</h1>
        <p>会呼吸的渐变背景</p>
      </div>
    </body>
    </html>
    """
}
