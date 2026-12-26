# Stitch 组件原稿

## Button

### Primary

```html
<div class="flex flex-wrap items-center gap-4">
      <div class="flex flex-col items-center gap-1">
        <span class="font-body text-label-md text-light-on-surface-variant">Default</span>
        <!-- COMPONENT: button-primary -->
        <button
          data-component-id="button-primary"
          data-component-type="button"
          data-component-variant="primary"
          type="button"
          class="inline-flex items-center justify-center gap-gutter-sm px-gutter-xl py-gutter-md rounded-full bg-light-primary text-light-on-primary font-body transition-colors duration-state-change ease-state-change hover:bg-light-primary-container focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-light-primary focus-visible:ring-offset-2 active:scale-[0.98]"
        >
          <span data-design-text-token="label-lg" class="font-body text-label-lg">保存账单</span>
        </button>
      </div>

      <div class="flex flex-col items-center gap-1">
        <span class="font-body text-label-md text-light-on-surface-variant">Secondary</span>
        <!-- COMPONENT: button-secondary -->
        <button
          data-component-id="button-secondary"
          data-component-type="button"
          data-component-variant="secondary"
          type="button"
          class="inline-flex items-center justify-center gap-gutter-sm px-gutter-lg py-gutter-md rounded-full bg-light-surface-container text-light-on-surface border border-light-outline-variant font-body transition-colors duration-state-change ease-state-change hover:bg-light-surface-container-high focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-light-primary"
        >
          <span data-design-text-token="label-lg" class="font-body text-label-lg">再记一笔</span>
        </button>
      </div>

      <div class="flex flex-col items-center gap-1">
        <span class="font-body text-label-md text-light-on-surface-variant">Disabled</span>
        <!-- COMPONENT: button-primary-disabled -->
        <button
          data-component-id="button-primary-disabled"
          data-component-type="button"
          data-component-variant="primary"
          type="button"
          disabled
          class="inline-flex items-center justify-center gap-gutter-sm px-gutter-xl py-gutter-md rounded-full bg-light-surface-container-high text-light-on-surface-variant opacity-60 cursor-not-allowed font-body"
        >
          <span data-design-text-token="label-lg" class="font-body text-label-lg">请输入金额</span>
        </button>
      </div>
    </div>
```

### Icon

```html
<div class="flex flex-wrap items-center gap-4">
      <!-- COMPONENT: button-icon -->
      <button
        data-component-id="button-icon"
        data-component-type="button"
        data-component-variant="icon"
        type="button"
        aria-label="关闭页面"
        class="inline-flex items-center justify-center w-10 h-10 rounded-full bg-light-surface-container-lowest text-light-on-surface border border-light-outline-variant transition-colors duration-state-change ease-state-change hover:bg-light-surface-container focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-light-primary"
      >
        <span class="material-symbols-outlined text-[20px]" aria-hidden="true">close</span>
      </button>
    </div>
```

### With Icon

```html
<div class="flex flex-wrap items-center gap-4">
      <!-- COMPONENT: button-with-icon -->
      <button
        data-component-id="button-with-icon"
        data-component-type="button"
        data-component-variant="with-icon"
        type="button"
        class="inline-flex items-center justify-center gap-gutter-sm px-gutter-lg py-gutter-md rounded-full bg-light-primary text-light-on-primary shadow-md transition-transform duration-state-change ease-state-change hover:bg-light-primary-container active:scale-[0.97] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-light-primary focus-visible:ring-offset-2"
      >
        <span class="material-symbols-outlined text-[20px]" aria-hidden="true">add</span>
        <span data-design-text-token="label-lg" class="font-body text-label-lg">记一笔</span>
      </button>
    </div>
```

## Card

### Elevated

```html
<div class="flex flex-wrap items-center gap-4">
      <!-- COMPONENT: card-elevated -->
      <article
        data-component-id="card-elevated"
        data-component-type="card"
        data-component-variant="elevated"
        class="w-full max-w-sm bg-light-surface-container-lowest rounded-lg p-gutter-lg border border-light-outline-variant/60 flex flex-col gap-gutter-md"
      >
        <header class="flex items-center justify-between">
          <div>
            <h3 data-design-text-token="title-md" class="font-body text-title-md text-light-on-surface">12月收支结余</h3>
            <p data-design-text-token="label-md" class="font-body text-label-md text-light-on-surface-variant">2026年12月 · 仅统计真实收支</p>
          </div>
          <span class="material-symbols-outlined text-light-primary text-[22px]" aria-hidden="true">account_balance_wallet</span>
        </header>
        <div class="flex items-baseline gap-gutter-xs">
          <span data-design-text-token="display-lg-mobile" class="font-headline text-display-lg-mobile text-light-on-surface tabular-nums">+¥6,420.50</span>
        </div>
      </article>
    </div>
```

### Action

```html
<div class="flex flex-wrap items-center gap-4">
      <!-- COMPONENT: card-action -->
      <article
        data-component-id="card-action"
        data-component-type="card"
        data-component-variant="action"
        class="w-full max-w-sm bg-light-surface-container-lowest rounded-lg p-gutter-lg border border-light-outline-variant/60 flex flex-col gap-gutter-md"
      >
        <header>
          <h3 data-design-text-token="title-md" class="font-body text-title-md text-light-on-surface">本月收入与支出</h3>
          <p data-design-text-token="label-md" class="font-body text-label-md text-light-on-surface-variant">共记录 42 笔账单</p>
        </header>
        <div>
          <p data-design-text-token="body-md" class="font-body text-body-md text-light-on-surface-variant">点击下方查看完整分类占比与日趋势。</p>
        </div>
        <footer class="flex items-center justify-end gap-gutter-sm">
          <button type="button" class="px-gutter-lg py-gutter-sm rounded-full bg-light-surface-container text-light-on-surface font-body text-label-md">查看明细</button>
        </footer>
      </article>
    </div>
```

### Interactive

```html
<div class="flex flex-wrap items-center gap-4">
      <!-- COMPONENT: card-interactive -->
      <a
        href="#stats"
        data-component-id="card-interactive"
        data-component-type="card"
        data-component-variant="interactive"
        class="w-full max-w-xs bg-light-surface-container-lowest rounded-md p-gutter-lg border border-light-outline-variant/60 flex flex-col gap-gutter-sm transition-colors duration-state-change hover:bg-light-surface-container-low focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-light-primary"
      >
        <header class="flex items-center justify-between">
          <h3 data-design-text-token="label-md" class="font-body text-label-md text-light-on-surface-variant">本月总支出</h3>
          <span class="material-symbols-outlined text-expense text-[18px]" aria-hidden="true">arrow_outward</span>
        </header>
        <div>
          <p data-design-text-token="headline-lg-mobile" class="font-headline text-headline-lg-mobile text-expense tabular-nums">-¥5,379.50</p>
        </div>
      </a>

      <!-- COMPONENT: card-interactive-2 -->
      <div
        role="button"
        tabindex="0"
        data-component-id="card-interactive-2"
        data-component-type="card"
        data-component-variant="interactive"
        class="w-full max-w-xs bg-light-surface-container-lowest rounded-md p-gutter-lg border border-light-outline-variant/60 flex flex-col gap-gutter-sm transition-colors duration-state-change hover:bg-light-surface-container-low focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-light-primary cursor-pointer"
      >
        <header class="flex items-center justify-between">
          <h3 data-design-text-token="label-md" class="font-body text-label-md text-light-on-surface-variant">本月总收入</h3>
          <span class="material-symbols-outlined text-income text-[18px]" aria-hidden="true">south_west</span>
        </header>
        <div>
          <p data-design-text-token="headline-lg-mobile" class="font-headline text-headline-lg-mobile text-income tabular-nums">+¥11,800.00</p>
        </div>
      </div>
    </div>
```

## Chip

### Action / Filter

```html
<div class="flex flex-wrap items-center gap-3">
      <!-- COMPONENT: chip-action -->
      <button
        data-component-id="chip-action"
        data-component-type="chip"
        data-component-variant="action"
        type="button"
        class="inline-flex items-center gap-gutter-xs px-gutter-md py-gutter-sm rounded-full bg-light-surface-container-lowest text-light-on-surface-variant border border-light-outline-variant transition-colors duration-state-change hover:bg-light-surface-container focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-light-primary"
      >
        <span data-design-text-token="label-md" class="font-body text-label-md">仅看支出</span>
      </button>

      <!-- COMPONENT: chip-filter-selected -->
      <button
        data-component-id="chip-filter-selected"
        data-component-type="chip"
        data-component-variant="filter"
        aria-pressed="true"
        type="button"
        class="inline-flex items-center gap-gutter-xs px-gutter-md py-gutter-sm rounded-full bg-light-primary text-light-on-primary transition-colors duration-state-change focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-light-primary"
      >
        <span data-design-text-token="label-md" class="font-body text-label-md">全部收支</span>
      </button>
    </div>
```

### Input

```html
<div class="flex flex-wrap items-center gap-3">
      <!-- COMPONENT: chip-input -->
      <span
        data-component-id="chip-input"
        data-component-type="chip"
        data-component-variant="input"
        class="inline-flex items-center gap-gutter-xs pl-gutter-md pr-gutter-sm py-gutter-xs rounded-full bg-light-surface-variant text-light-on-surface-variant"
      >
        <span data-design-text-token="label-md" class="font-body text-label-md">#工作日</span>
        <button type="button" aria-label="移除标签 工作日" class="inline-flex items-center justify-center w-5 h-5 rounded-full hover:bg-light-surface-container-high">
          <span class="material-symbols-outlined text-[14px]" aria-hidden="true">close</span>
        </button>
      </span>
    </div>
```

### With Icon

```html
<div class="flex flex-wrap items-center gap-3">
      <!-- COMPONENT: chip-with-icon -->
      <button
        data-component-id="chip-with-icon"
        data-component-type="chip"
        data-component-variant="with-icon"
        type="button"
        class="inline-flex items-center gap-gutter-xs px-gutter-md py-gutter-sm rounded-full bg-light-surface-container-lowest text-light-on-surface border border-light-outline-variant transition-colors duration-state-change hover:bg-light-surface-container focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-light-primary"
      >
        <span class="material-symbols-outlined text-[16px] text-light-primary" aria-hidden="true">account_balance_wallet</span>
        <span data-design-text-token="label-md" class="font-body text-label-md">微信零钱</span>
      </button>
    </div>
```

## Input Field

### Text

```html
<div class="flex flex-wrap items-center gap-4">
      <!-- COMPONENT: input-field-text -->
      <label data-component-id="input-field-text" data-component-type="input-field" data-component-variant="text" class="w-full max-w-sm flex flex-col gap-gutter-xs">
        <span data-design-text-token="label-md" class="font-body text-label-md text-light-on-surface">账单备注（选填）</span>
        <input
          type="text"
          placeholder="例如：星巴克美式、地铁通勤"
          aria-describedby="input-field-text-1-hint"
          class="w-full px-gutter-lg py-gutter-md rounded-DEFAULT bg-light-surface-container-lowest border border-light-outline-variant text-light-on-surface font-body text-body-md placeholder:text-light-on-surface-variant focus:border-light-primary focus:ring-2 focus:ring-light-primary/20 focus:outline-none"
        >
        <span id="input-field-text-1-hint" data-design-text-token="label-sm" class="font-body text-label-sm text-light-on-surface-variant">简短描述这笔消费或收入来源</span>
      </label>
    </div>
```

### With Icon

```html
<div class="flex flex-wrap items-center gap-4">
      <!-- COMPONENT: input-field-icon -->
      <label data-component-id="input-field-icon" data-component-type="input-field" data-component-variant="with-icon" class="w-full max-w-sm flex flex-col gap-gutter-xs">
        <span data-design-text-token="label-md" class="font-body text-label-md text-light-on-surface">搜索账单</span>
        <div class="relative flex items-center">
          <span class="material-symbols-outlined text-light-on-surface-variant text-[18px] absolute left-gutter-md pointer-events-none" aria-hidden="true">search</span>
          <input
            type="search"
            placeholder="搜索备注、分类或标签"
            class="w-full pl-10 pr-gutter-lg py-gutter-sm rounded-full bg-light-surface-container-lowest border border-light-outline-variant text-light-on-surface font-body text-body-md placeholder:text-light-on-surface-variant focus:border-light-primary focus:ring-2 focus:ring-light-primary/20 focus:outline-none"
          >
        </div>
        <span id="input-field-icon-1-hint" data-design-text-token="label-sm" class="font-body text-label-sm text-light-on-surface-variant">支持按关键词快速过滤收支流水</span>
      </label>
    </div>
```

## List

### Single Line

```html
<div class="flex flex-wrap items-center gap-4">
      <!-- COMPONENT: list-single -->
      <ul
        data-component-id="list-single"
        data-component-type="list"
        data-component-variant="single-line"
        class="w-full max-w-sm bg-light-surface-container-lowest rounded-md border border-light-outline-variant/60 divide-y divide-light-surface-container"
      >
        <li class="px-gutter-lg py-gutter-md flex items-center justify-between">
          <span data-design-text-token="body-md" class="font-body text-body-md text-light-on-surface">按月导出账单</span>
          <span class="material-symbols-outlined text-light-on-surface-variant text-[18px]" aria-hidden="true">chevron_right</span>
        </li>
      </ul>
    </div>
```

### Two Line

```html
<div class="flex flex-wrap items-center gap-4">
      <!-- COMPONENT: list-two-line -->
      <ul
        data-component-id="list-two-line"
        data-component-type="list"
        data-component-variant="two-line"
        class="w-full max-w-sm bg-light-surface-container-lowest rounded-md border border-light-outline-variant/60 divide-y divide-light-surface-container"
      >
        <li class="px-gutter-lg py-gutter-md flex items-center justify-between gap-gutter-md">
          <div class="flex items-center gap-gutter-md min-w-0">
            <span class="w-10 h-10 rounded-full bg-expense-container text-on-expense-container inline-flex items-center justify-center shrink-0">
              <span class="material-symbols-outlined text-[20px]" aria-hidden="true">restaurant</span>
            </span>
            <div class="flex flex-col min-w-0">
              <span data-design-text-token="body-md" class="font-body text-body-md font-medium text-light-on-surface">餐饮 · 精品轻食沙拉</span>
              <span data-design-text-token="label-sm" class="font-body text-label-sm text-light-on-surface-variant">12:24 · 微信支付</span>
            </div>
          </div>
          <span data-design-text-token="title-md" class="font-headline text-title-md text-expense tabular-nums shrink-0">-¥38.00</span>
        </li>
      </ul>
    </div>
```

### With Leading Icon

```html
<div class="flex flex-wrap items-center gap-4">
      <!-- COMPONENT: list-leading-icon -->
      <ul
        data-component-id="list-leading-icon"
        data-component-type="list"
        data-component-variant="with-leading-icon"
        class="w-full max-w-sm bg-light-surface-container-lowest rounded-md border border-light-outline-variant/60 divide-y divide-light-surface-container"
      >
        <li class="px-gutter-lg py-gutter-md flex items-center gap-gutter-md">
          <span class="material-symbols-outlined text-light-primary text-[20px]" aria-hidden="true">payments</span>
          <span data-design-text-token="body-md" class="font-body text-body-md text-light-on-surface">薪资收入</span>
        </li>
      </ul>
    </div>
```

### With Trailing Action

```html
<div class="flex flex-wrap items-center gap-4">
      <!-- COMPONENT: list-trailing-action -->
      <ul
        data-component-id="list-trailing-action"
        data-component-type="list"
        data-component-variant="with-trailing-action"
        class="w-full max-w-sm bg-light-surface-container-lowest rounded-md border border-light-outline-variant/60 divide-y divide-light-surface-container"
      >
        <li class="px-gutter-lg py-gutter-md flex items-center justify-between">
          <span data-design-text-token="body-md" class="font-body text-body-md text-light-on-surface">招商银行储蓄卡</span>
          <button type="button" aria-label="移除账户" class="p-gutter-xs rounded-full text-light-on-surface-variant hover:bg-light-surface-container">
            <span class="material-symbols-outlined text-[18px]" aria-hidden="true">delete</span>
          </button>
        </li>
      </ul>
    </div>
```

### Interactive

```html
<div class="flex flex-wrap items-center gap-4">
      <!-- COMPONENT: list-interactive -->
      <nav aria-label="快速跳转" class="w-full max-w-xs">
        <ul
          data-component-id="list-interactive"
          data-component-type="list"
          data-component-variant="interactive"
          class="bg-light-surface-container-lowest rounded-md border border-light-outline-variant/60 divide-y divide-light-surface-container overflow-hidden"
        >
          <li>
            <a href="#overview" aria-current="page" class="block px-gutter-lg py-gutter-md bg-light-surface-variant/40 text-light-primary">
              <span data-design-text-token="body-md" class="font-body text-body-md font-medium">本月概览</span>
            </a>
          </li>
          <li>
            <a href="#ledger" class="block px-gutter-lg py-gutter-md text-light-on-surface hover:bg-light-surface-container-low">
              <span data-design-text-token="body-md" class="font-body text-body-md">全部明细</span>
            </a>
          </li>
        </ul>
      </nav>

      <!-- COMPONENT: list-interactive-2 -->
      <ul
        data-component-id="list-interactive-2"
        data-component-type="list"
        data-component-variant="interactive"
        role="menu"
        class="w-full max-w-xs bg-light-surface-container-lowest rounded-md border border-light-outline-variant/60 divide-y divide-light-surface-container overflow-hidden"
      >
        <li role="none">
          <button role="menuitem" type="button" class="w-full text-left px-gutter-lg py-gutter-md text-light-on-surface hover:bg-light-surface-container-low">
            <span data-design-text-token="body-md" class="font-body text-body-md">编辑该笔账单</span>
          </button>
        </li>
      </ul>
    </div>
```

## Tabs

### Horizontal

```html
<div class="flex flex-wrap items-center gap-4">
      <!-- COMPONENT: tabs-horizontal -->
      <div
        data-component-id="tabs-horizontal"
        data-component-type="tabs"
        data-component-variant="horizontal"
        class="w-full max-w-sm"
      >
        <div role="tablist" aria-label="主视图切换" class="grid grid-cols-3 p-gutter-xs rounded-full bg-light-surface-container">
          <button
            role="tab"
            id="tab-overview"
            aria-selected="true"
            aria-controls="panel-overview"
            tabindex="0"
            class="py-gutter-sm px-gutter-md rounded-full bg-light-surface-container-lowest text-light-primary shadow-sm transition-colors duration-state-change"
          >
            <span data-design-text-token="label-lg" class="font-body text-label-lg">概览</span>
          </button>
          <button
            role="tab"
            id="tab-ledger"
            aria-selected="false"
            aria-controls="panel-ledger"
            tabindex="-1"
            class="py-gutter-sm px-gutter-md rounded-full text-light-on-surface-variant hover:text-light-on-surface transition-colors duration-state-change"
          >
            <span data-design-text-token="label-lg" class="font-body text-label-lg">明细</span>
          </button>
          <button
            role="tab"
            id="tab-stats"
            aria-selected="false"
            aria-controls="panel-stats"
            tabindex="-1"
            class="py-gutter-sm px-gutter-md rounded-full text-light-on-surface-variant hover:text-light-on-surface transition-colors duration-state-change"
          >
            <span data-design-text-token="label-lg" class="font-body text-label-lg">统计</span>
          </button>
        </div>

        <div
          role="tabpanel"
          id="panel-overview"
          aria-labelledby="tab-overview"
          tabindex="0"
          class="mt-gutter-md"
        >
          <p class="font-body text-body-md text-light-on-surface-variant">当前展示：概览内容区</p>
        </div>
      </div>
    </div>
```

### With Icon

```html
<div class="flex flex-wrap items-center gap-4">
      <!-- COMPONENT: tabs-with-icon -->
      <div
        data-component-id="tabs-with-icon"
        data-component-type="tabs"
        data-component-variant="with-icon"
        class="w-full max-w-xs"
      >
        <div role="tablist" aria-label="收支类型" class="grid grid-cols-2 p-gutter-xs rounded-full bg-light-surface-container">
          <button
            role="tab"
            id="tab-expense"
            aria-selected="true"
            aria-controls="panel-expense"
            tabindex="0"
            class="inline-flex items-center justify-center gap-gutter-xs py-gutter-sm px-gutter-md rounded-full bg-light-surface-container-lowest text-expense shadow-sm"
          >
            <span class="material-symbols-outlined text-[16px]" aria-hidden="true">arrow_outward</span>
            <span data-design-text-token="label-lg" class="font-body text-label-lg">支出</span>
          </button>
          <button
            role="tab"
            id="tab-income"
            aria-selected="false"
            aria-controls="panel-income"
            tabindex="-1"
            class="inline-flex items-center justify-center gap-gutter-xs py-gutter-sm px-gutter-md rounded-full text-light-on-surface-variant hover:text-light-on-surface"
          >
            <span class="material-symbols-outlined text-[16px]" aria-hidden="true">south_west</span>
            <span data-design-text-token="label-lg" class="font-body text-label-lg">收入</span>
          </button>
        </div>

        <div
          role="tabpanel"
          id="panel-expense"
          aria-labelledby="tab-expense"
          tabindex="0"
          class="mt-gutter-md"
        >
          <p class="font-body text-body-md text-light-on-surface-variant">支出分类与趋势</p>
        </div>
      </div>
    </div>
```
