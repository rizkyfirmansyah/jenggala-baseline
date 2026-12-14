---
title: "Enumerator Assignments & Survey Tracking"
subtitle: "Daily fieldwork progress from the approved sample and Kobo submissions"
format:
  html:
    toc: true
    code-fold: true
    embed-resources: false
execute:
  echo: false
  warning: false
---

This dashboard brings together the approved sample, Kobo interview submissions, and non-response records. The summary below is refreshed when this Quarto page is rendered. The linked **Jenggala field tracker** is the working source of truth for current respondent-level assignments and follow-up; access to it should be limited to the field team.

> **For enumerators:** open the `Enumerator_Assignments` tab in the field tracker and use the rows assigned to you for the date shown. Record each interview or non-response in the Kobo form using the respondent's assigned sample ID.
>
> **For supervisors and the quantitative lead:** review `Ongoing_Results` for completion and follow-up, and `Reserve_Suggestions` for possible replacements. A suggested reserve is not an approved replacement; follow the project's replacement protocol.



## Current progress

**Last refreshed:** 15 Dec 2026, 06:22 WIB  
**Working tracker:** [Open the Jenggala field tracker](https://docs.google.com/spreadsheets/d/1bBblJb7igryDn6Fd0lw-jnmWVXpHZ1lfClXUXo65vmc/edit)

<div class='kpi-row'><div class='kpi'><strong>530</strong><span>assigned in the main sample</span></div><div class='kpi'><strong>0</strong><span>completed interviews</span></div><div class='kpi'><strong>530</strong><span>still to complete</span></div><div class='kpi'><strong>0</strong><span>overdue follow-ups</span></div><div class='kpi'><strong>0</strong><span>non-response records</span></div></div>

```{=html}
<style>
.kpi-row { display:grid; grid-template-columns:repeat(auto-fit,minmax(145px,1fr)); gap:12px; margin:1rem 0 1.5rem; }
.kpi { padding:16px; border-radius:8px; background:#eef5f4; border-left:4px solid #176b78; }
.kpi strong { display:block; font-size:1.7rem; color:#164f58; }
.kpi span { display:block; font-size:.9rem; margin-top:4px; }
</style>
```

The figures count assigned **main-sample respondents**. “Still to complete” includes any assignment not currently marked completed, including upcoming interviews and logged non-responses. Use the tables below to see where follow-up is needed.

## Where interviews stand

This chart groups assignments by their current status. “Overdue” means the planned date has passed and no completion or non-response was matched. A logged non-response is shown separately so supervisors can review its disposition.


::: {.cell}
::: {.cell-output-display}
![](kobo-tracking_files/figure-html/unnamed-chunk-3-1.png){width=864}
:::
:::


## Progress by district

Use this comparison to spot districts with a growing follow-up queue. Percent complete is completed interviews divided by assigned main-sample interviews.


::: {.cell}
::: {.cell-output-display}
![](kobo-tracking_files/figure-html/unnamed-chunk-4-1.png){width=864}
:::
:::



::: {.cell tbl-cap='District summary. Follow-up combines overdue assignments and non-responses awaiting follow-up.'}
::: {.cell-output-display}

```{=html}
<div class="datatables html-widget html-fill-item" id="htmlwidget-850e6f2bed0aa51a9cd8" style="width:100%;height:auto;"></div>
<script type="application/json" data-for="htmlwidget-850e6f2bed0aa51a9cd8">{"x":{"filter":"none","vertical":false,"caption":"<caption>District summary<\/caption>","data":[["Kupang","Nagekeo","TTS","TTU","Takalar"],[106,106,106,106,106],[0,0,0,0,0],[0,0,0,0,0],[106,106,106,106,106],[0,0,0,0,0]],"container":"<table class=\"display\">\n  <thead>\n    <tr>\n      <th>Kabupaten<\/th>\n      <th>Assigned<\/th>\n      <th>Completed<\/th>\n      <th>Needs follow-up<\/th>\n      <th>Not yet due<\/th>\n      <th>Completion (%)<\/th>\n    <\/tr>\n  <\/thead>\n<\/table>","options":{"dom":"t","pageLength":10,"ordering":false,"columnDefs":[{"targets":5,"render":"function(data, type, row, meta) {\n    return type !== 'display' ? data : DTWidget.formatPercentage(data, 1, 3, \",\", \".\", null);\n  }"},{"className":"dt-right","targets":[1,2,3,4,5]},{"name":"Kabupaten","targets":0},{"name":"Assigned","targets":1},{"name":"Completed","targets":2},{"name":"Needs follow-up","targets":3},{"name":"Not yet due","targets":4},{"name":"Completion (%)","targets":5}],"order":[],"autoWidth":false,"orderClasses":false},"selection":{"mode":"multiple","selected":null,"target":"row","selectable":null}},"evals":["options.columnDefs.0.render"],"jsHooks":[]}</script>
```

:::
:::


## Daily plan and enumerator workload

These summaries show assignment volumes without displaying respondent IDs, addresses, or interview records on the website. Open the private tracker for the actual respondent lists and follow-up details.


::: {.cell tbl-cap='Daily assignment counts by district.'}
::: {.cell-output-display}

```{=html}
<div class="datatables html-widget html-fill-item" id="htmlwidget-38d45aed34f70c05f234" style="width:100%;height:auto;"></div>
<script type="application/json" data-for="htmlwidget-38d45aed34f70c05f234">{"x":{"filter":"top","vertical":false,"filterHTML":"<tr>\n  <td data-type=\"character\" style=\"vertical-align: top;\">\n    <div class=\"form-group has-feedback\" style=\"margin-bottom: auto;\">\n      <input type=\"search\" placeholder=\"All\" class=\"form-control\" style=\"width: 100%;\"/>\n      <span class=\"glyphicon glyphicon-remove-circle form-control-feedback\"><\/span>\n    <\/div>\n  <\/td>\n  <td data-type=\"character\" style=\"vertical-align: top;\">\n    <div class=\"form-group has-feedback\" style=\"margin-bottom: auto;\">\n      <input type=\"search\" placeholder=\"All\" class=\"form-control\" style=\"width: 100%;\"/>\n      <span class=\"glyphicon glyphicon-remove-circle form-control-feedback\"><\/span>\n    <\/div>\n  <\/td>\n  <td data-type=\"integer\" style=\"vertical-align: top;\">\n    <div class=\"form-group has-feedback\" style=\"margin-bottom: auto;\">\n      <input type=\"search\" placeholder=\"All\" class=\"form-control\" style=\"width: 100%;\"/>\n      <span class=\"glyphicon glyphicon-remove-circle form-control-feedback\"><\/span>\n    <\/div>\n    <div style=\"display: none;position: absolute;width: 200px;opacity: 1\">\n      <div data-min=\"2\" data-max=\"8\"><\/div>\n      <span style=\"float: left;\"><\/span>\n      <span style=\"float: right;\"><\/span>\n    <\/div>\n  <\/td>\n  <td data-type=\"integer\" style=\"vertical-align: top;\">\n    <div class=\"form-group has-feedback\" style=\"margin-bottom: auto;\">\n      <input type=\"search\" placeholder=\"All\" class=\"form-control\" style=\"width: 100%;\" disabled=\"\"/>\n      <span class=\"glyphicon glyphicon-remove-circle form-control-feedback\"><\/span>\n    <\/div>\n    <div style=\"display: none;position: absolute;width: 200px;opacity: 1\">\n      <div data-min=\"0\" data-max=\"1\"><\/div>\n      <span style=\"float: left;\"><\/span>\n      <span style=\"float: right;\"><\/span>\n    <\/div>\n  <\/td>\n  <td data-type=\"integer\" style=\"vertical-align: top;\">\n    <div class=\"form-group has-feedback\" style=\"margin-bottom: auto;\">\n      <input type=\"search\" placeholder=\"All\" class=\"form-control\" style=\"width: 100%;\" disabled=\"\"/>\n      <span class=\"glyphicon glyphicon-remove-circle form-control-feedback\"><\/span>\n    <\/div>\n    <div style=\"display: none;position: absolute;width: 200px;opacity: 1\">\n      <div data-min=\"0\" data-max=\"1\"><\/div>\n      <span style=\"float: left;\"><\/span>\n      <span style=\"float: right;\"><\/span>\n    <\/div>\n  <\/td>\n<\/tr>","data":[["Mon, 04 Jan 2027","Mon, 04 Jan 2027","Mon, 04 Jan 2027","Mon, 04 Jan 2027","Mon, 04 Jan 2027","Tue, 05 Jan 2027","Tue, 05 Jan 2027","Tue, 05 Jan 2027","Tue, 05 Jan 2027","Tue, 05 Jan 2027","Wed, 06 Jan 2027","Wed, 06 Jan 2027","Wed, 06 Jan 2027","Wed, 06 Jan 2027","Wed, 06 Jan 2027","Thu, 07 Jan 2027","Thu, 07 Jan 2027","Thu, 07 Jan 2027","Thu, 07 Jan 2027","Thu, 07 Jan 2027","Fri, 08 Jan 2027","Fri, 08 Jan 2027","Fri, 08 Jan 2027","Fri, 08 Jan 2027","Fri, 08 Jan 2027","Sat, 09 Jan 2027","Sat, 09 Jan 2027","Sat, 09 Jan 2027","Sat, 09 Jan 2027","Sat, 09 Jan 2027","Sun, 10 Jan 2027","Sun, 10 Jan 2027","Sun, 10 Jan 2027","Sun, 10 Jan 2027","Sun, 10 Jan 2027","Mon, 11 Jan 2027","Mon, 11 Jan 2027","Mon, 11 Jan 2027","Mon, 11 Jan 2027","Mon, 11 Jan 2027","Tue, 12 Jan 2027","Tue, 12 Jan 2027","Tue, 12 Jan 2027","Tue, 12 Jan 2027","Tue, 12 Jan 2027","Wed, 13 Jan 2027","Wed, 13 Jan 2027","Wed, 13 Jan 2027","Wed, 13 Jan 2027","Wed, 13 Jan 2027","Thu, 14 Jan 2027","Thu, 14 Jan 2027","Thu, 14 Jan 2027","Thu, 14 Jan 2027","Thu, 14 Jan 2027","Fri, 15 Jan 2027","Fri, 15 Jan 2027","Fri, 15 Jan 2027","Fri, 15 Jan 2027","Fri, 15 Jan 2027","Sat, 16 Jan 2027","Sat, 16 Jan 2027","Sat, 16 Jan 2027","Sat, 16 Jan 2027","Sat, 16 Jan 2027","Sun, 17 Jan 2027","Sun, 17 Jan 2027","Sun, 17 Jan 2027","Sun, 17 Jan 2027","Sun, 17 Jan 2027"],["Kupang","Nagekeo","TTS","TTU","Takalar","Kupang","Nagekeo","TTS","TTU","Takalar","Kupang","Nagekeo","TTS","TTU","Takalar","Kupang","Nagekeo","TTS","TTU","Takalar","Kupang","Nagekeo","TTS","TTU","Takalar","Kupang","Nagekeo","TTS","TTU","Takalar","Kupang","Nagekeo","TTS","TTU","Takalar","Kupang","Nagekeo","TTS","TTU","Takalar","Kupang","Nagekeo","TTS","TTU","Takalar","Kupang","Nagekeo","TTS","TTU","Takalar","Kupang","Nagekeo","TTS","TTU","Takalar","Kupang","Nagekeo","TTS","TTU","Takalar","Kupang","Nagekeo","TTS","TTU","Takalar","Kupang","Nagekeo","TTS","TTU","Takalar"],[8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,2,2,2,2,2],[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0]],"container":"<table class=\"display\">\n  <thead>\n    <tr>\n      <th>Date<\/th>\n      <th>Kabupaten<\/th>\n      <th>Planned interviews<\/th>\n      <th>Completed<\/th>\n      <th>Needs follow-up<\/th>\n    <\/tr>\n  <\/thead>\n<\/table>","options":{"pageLength":10,"lengthMenu":[10,25,50],"ordering":false,"scrollX":true,"columnDefs":[{"className":"dt-right","targets":[2,3,4]},{"name":"Date","targets":0},{"name":"Kabupaten","targets":1},{"name":"Planned interviews","targets":2},{"name":"Completed","targets":3},{"name":"Needs follow-up","targets":4}],"order":[],"autoWidth":false,"orderClasses":false,"orderCellsTop":true},"selection":{"mode":"multiple","selected":null,"target":"row","selectable":null}},"evals":[],"jsHooks":[]}</script>
```

:::
:::



::: {.cell tbl-cap='Enumerator workload by date. Counts only; respondent details are in the restricted tracker.'}
::: {.cell-output-display}

```{=html}
<div class="datatables html-widget html-fill-item" id="htmlwidget-b6aff620459432012fe8" style="width:100%;height:auto;"></div>
<script type="application/json" data-for="htmlwidget-b6aff620459432012fe8">{"x":{"filter":"top","vertical":false,"filterHTML":"<tr>\n  <td data-type=\"character\" style=\"vertical-align: top;\">\n    <div class=\"form-group has-feedback\" style=\"margin-bottom: auto;\">\n      <input type=\"search\" placeholder=\"All\" class=\"form-control\" style=\"width: 100%;\"/>\n      <span class=\"glyphicon glyphicon-remove-circle form-control-feedback\"><\/span>\n    <\/div>\n  <\/td>\n  <td data-type=\"character\" style=\"vertical-align: top;\">\n    <div class=\"form-group has-feedback\" style=\"margin-bottom: auto;\">\n      <input type=\"search\" placeholder=\"All\" class=\"form-control\" style=\"width: 100%;\"/>\n      <span class=\"glyphicon glyphicon-remove-circle form-control-feedback\"><\/span>\n    <\/div>\n  <\/td>\n  <td data-type=\"character\" style=\"vertical-align: top;\">\n    <div class=\"form-group has-feedback\" style=\"margin-bottom: auto;\">\n      <input type=\"search\" placeholder=\"All\" class=\"form-control\" style=\"width: 100%;\"/>\n      <span class=\"glyphicon glyphicon-remove-circle form-control-feedback\"><\/span>\n    <\/div>\n  <\/td>\n  <td data-type=\"integer\" style=\"vertical-align: top;\">\n    <div class=\"form-group has-feedback\" style=\"margin-bottom: auto;\">\n      <input type=\"search\" placeholder=\"All\" class=\"form-control\" style=\"width: 100%;\"/>\n      <span class=\"glyphicon glyphicon-remove-circle form-control-feedback\"><\/span>\n    <\/div>\n    <div style=\"display: none;position: absolute;width: 200px;opacity: 1\">\n      <div data-min=\"2\" data-max=\"4\"><\/div>\n      <span style=\"float: left;\"><\/span>\n      <span style=\"float: right;\"><\/span>\n    <\/div>\n  <\/td>\n  <td data-type=\"integer\" style=\"vertical-align: top;\">\n    <div class=\"form-group has-feedback\" style=\"margin-bottom: auto;\">\n      <input type=\"search\" placeholder=\"All\" class=\"form-control\" style=\"width: 100%;\" disabled=\"\"/>\n      <span class=\"glyphicon glyphicon-remove-circle form-control-feedback\"><\/span>\n    <\/div>\n    <div style=\"display: none;position: absolute;width: 200px;opacity: 1\">\n      <div data-min=\"0\" data-max=\"1\"><\/div>\n      <span style=\"float: left;\"><\/span>\n      <span style=\"float: right;\"><\/span>\n    <\/div>\n  <\/td>\n  <td data-type=\"integer\" style=\"vertical-align: top;\">\n    <div class=\"form-group has-feedback\" style=\"margin-bottom: auto;\">\n      <input type=\"search\" placeholder=\"All\" class=\"form-control\" style=\"width: 100%;\" disabled=\"\"/>\n      <span class=\"glyphicon glyphicon-remove-circle form-control-feedback\"><\/span>\n    <\/div>\n    <div style=\"display: none;position: absolute;width: 200px;opacity: 1\">\n      <div data-min=\"0\" data-max=\"1\"><\/div>\n      <span style=\"float: left;\"><\/span>\n      <span style=\"float: right;\"><\/span>\n    <\/div>\n  <\/td>\n<\/tr>","data":[["Mon, 04 Jan 2027","Mon, 04 Jan 2027","Mon, 04 Jan 2027","Mon, 04 Jan 2027","Mon, 04 Jan 2027","Mon, 04 Jan 2027","Mon, 04 Jan 2027","Mon, 04 Jan 2027","Mon, 04 Jan 2027","Mon, 04 Jan 2027","Mon, 04 Jan 2027","Tue, 05 Jan 2027","Tue, 05 Jan 2027","Tue, 05 Jan 2027","Tue, 05 Jan 2027","Tue, 05 Jan 2027","Tue, 05 Jan 2027","Tue, 05 Jan 2027","Tue, 05 Jan 2027","Tue, 05 Jan 2027","Tue, 05 Jan 2027","Tue, 05 Jan 2027","Wed, 06 Jan 2027","Wed, 06 Jan 2027","Wed, 06 Jan 2027","Wed, 06 Jan 2027","Wed, 06 Jan 2027","Wed, 06 Jan 2027","Wed, 06 Jan 2027","Wed, 06 Jan 2027","Wed, 06 Jan 2027","Wed, 06 Jan 2027","Wed, 06 Jan 2027","Thu, 07 Jan 2027","Thu, 07 Jan 2027","Thu, 07 Jan 2027","Thu, 07 Jan 2027","Thu, 07 Jan 2027","Thu, 07 Jan 2027","Thu, 07 Jan 2027","Thu, 07 Jan 2027","Thu, 07 Jan 2027","Thu, 07 Jan 2027","Thu, 07 Jan 2027","Fri, 08 Jan 2027","Fri, 08 Jan 2027","Fri, 08 Jan 2027","Fri, 08 Jan 2027","Fri, 08 Jan 2027","Fri, 08 Jan 2027","Fri, 08 Jan 2027","Fri, 08 Jan 2027","Fri, 08 Jan 2027","Fri, 08 Jan 2027","Fri, 08 Jan 2027","Sat, 09 Jan 2027","Sat, 09 Jan 2027","Sat, 09 Jan 2027","Sat, 09 Jan 2027","Sat, 09 Jan 2027","Sat, 09 Jan 2027","Sat, 09 Jan 2027","Sat, 09 Jan 2027","Sat, 09 Jan 2027","Sat, 09 Jan 2027","Sat, 09 Jan 2027","Sun, 10 Jan 2027","Sun, 10 Jan 2027","Sun, 10 Jan 2027","Sun, 10 Jan 2027","Sun, 10 Jan 2027","Sun, 10 Jan 2027","Sun, 10 Jan 2027","Sun, 10 Jan 2027","Sun, 10 Jan 2027","Sun, 10 Jan 2027","Sun, 10 Jan 2027","Mon, 11 Jan 2027","Mon, 11 Jan 2027","Mon, 11 Jan 2027","Mon, 11 Jan 2027","Mon, 11 Jan 2027","Mon, 11 Jan 2027","Mon, 11 Jan 2027","Mon, 11 Jan 2027","Mon, 11 Jan 2027","Mon, 11 Jan 2027","Mon, 11 Jan 2027","Tue, 12 Jan 2027","Tue, 12 Jan 2027","Tue, 12 Jan 2027","Tue, 12 Jan 2027","Tue, 12 Jan 2027","Tue, 12 Jan 2027","Tue, 12 Jan 2027","Tue, 12 Jan 2027","Tue, 12 Jan 2027","Tue, 12 Jan 2027","Tue, 12 Jan 2027","Wed, 13 Jan 2027","Wed, 13 Jan 2027","Wed, 13 Jan 2027","Wed, 13 Jan 2027","Wed, 13 Jan 2027","Wed, 13 Jan 2027","Wed, 13 Jan 2027","Wed, 13 Jan 2027","Wed, 13 Jan 2027","Wed, 13 Jan 2027","Wed, 13 Jan 2027","Thu, 14 Jan 2027","Thu, 14 Jan 2027","Thu, 14 Jan 2027","Thu, 14 Jan 2027","Thu, 14 Jan 2027","Thu, 14 Jan 2027","Thu, 14 Jan 2027","Thu, 14 Jan 2027","Thu, 14 Jan 2027","Thu, 14 Jan 2027","Thu, 14 Jan 2027","Fri, 15 Jan 2027","Fri, 15 Jan 2027","Fri, 15 Jan 2027","Fri, 15 Jan 2027","Fri, 15 Jan 2027","Fri, 15 Jan 2027","Fri, 15 Jan 2027","Fri, 15 Jan 2027","Fri, 15 Jan 2027","Fri, 15 Jan 2027","Fri, 15 Jan 2027","Sat, 16 Jan 2027","Sat, 16 Jan 2027","Sat, 16 Jan 2027","Sat, 16 Jan 2027","Sat, 16 Jan 2027","Sat, 16 Jan 2027","Sat, 16 Jan 2027","Sat, 16 Jan 2027","Sat, 16 Jan 2027","Sat, 16 Jan 2027","Sat, 16 Jan 2027","Sun, 17 Jan 2027","Sun, 17 Jan 2027","Sun, 17 Jan 2027","Sun, 17 Jan 2027","Sun, 17 Jan 2027"],["Kupang","Kupang","Nagekeo","Nagekeo","TTS","TTS","TTU","TTU","Takalar","Takalar","Takalar","Kupang","Kupang","Nagekeo","Nagekeo","TTS","TTS","TTU","TTU","Takalar","Takalar","Takalar","Kupang","Kupang","Nagekeo","Nagekeo","TTS","TTS","TTU","TTU","Takalar","Takalar","Takalar","Kupang","Kupang","Nagekeo","Nagekeo","TTS","TTS","TTU","TTU","Takalar","Takalar","Takalar","Kupang","Kupang","Nagekeo","Nagekeo","TTS","TTS","TTU","TTU","Takalar","Takalar","Takalar","Kupang","Kupang","Nagekeo","Nagekeo","TTS","TTS","TTU","TTU","Takalar","Takalar","Takalar","Kupang","Kupang","Nagekeo","Nagekeo","TTS","TTS","TTU","TTU","Takalar","Takalar","Takalar","Kupang","Kupang","Nagekeo","Nagekeo","TTS","TTS","TTU","TTU","Takalar","Takalar","Takalar","Kupang","Kupang","Nagekeo","Nagekeo","TTS","TTS","TTU","TTU","Takalar","Takalar","Takalar","Kupang","Kupang","Nagekeo","Nagekeo","TTS","TTS","TTU","TTU","Takalar","Takalar","Takalar","Kupang","Kupang","Nagekeo","Nagekeo","TTS","TTS","TTU","TTU","Takalar","Takalar","Takalar","Kupang","Kupang","Nagekeo","Nagekeo","TTS","TTS","TTU","TTU","Takalar","Takalar","Takalar","Kupang","Kupang","Nagekeo","Nagekeo","TTS","TTS","TTU","TTU","Takalar","Takalar","Takalar","Kupang","Nagekeo","TTS","TTU","Takalar"],["Charles","Yuni","Meri","Sandro","Ando","Marlyn","Deni","Septilina","M. Kasim","Riska","Susi","Charles","Yuni","Meri","Sandro","Ando","Marlyn","Deni","Septilina","M. Kasim","Riska","Susi","Charles","Yuni","Meri","Sandro","Ando","Marlyn","Deni","Septilina","M. Kasim","Riska","Susi","Charles","Yuni","Meri","Sandro","Ando","Marlyn","Deni","Septilina","M. Kasim","Riska","Susi","Charles","Yuni","Meri","Sandro","Ando","Marlyn","Deni","Septilina","M. Kasim","Riska","Susi","Charles","Yuni","Meri","Sandro","Ando","Marlyn","Deni","Septilina","M. Kasim","Riska","Susi","Charles","Yuni","Meri","Sandro","Ando","Marlyn","Deni","Septilina","M. Kasim","Riska","Susi","Charles","Yuni","Meri","Sandro","Ando","Marlyn","Deni","Septilina","M. Kasim","Riska","Susi","Charles","Yuni","Meri","Sandro","Ando","Marlyn","Deni","Septilina","M. Kasim","Riska","Susi","Charles","Yuni","Meri","Sandro","Ando","Marlyn","Deni","Septilina","M. Kasim","Riska","Susi","Charles","Yuni","Meri","Sandro","Ando","Marlyn","Deni","Septilina","M. Kasim","Riska","Susi","Charles","Yuni","Meri","Sandro","Ando","Marlyn","Deni","Septilina","M. Kasim","Riska","Susi","Charles","Yuni","Meri","Sandro","Ando","Marlyn","Deni","Septilina","M. Kasim","Riska","Susi","Charles","Sandro","Ando","Deni","M. Kasim"],[4,4,4,4,4,4,4,4,4,2,2,4,4,4,4,4,4,4,4,4,2,2,4,4,4,4,4,4,4,4,4,2,2,4,4,4,4,4,4,4,4,4,2,2,4,4,4,4,4,4,4,4,4,2,2,4,4,4,4,4,4,4,4,4,2,2,4,4,4,4,4,4,4,4,4,2,2,4,4,4,4,4,4,4,4,4,2,2,4,4,4,4,4,4,4,4,4,2,2,4,4,4,4,4,4,4,4,4,2,2,4,4,4,4,4,4,4,4,4,2,2,4,4,4,4,4,4,4,4,4,2,2,4,4,4,4,4,4,4,4,4,2,2,2,2,2,2,2],[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0]],"container":"<table class=\"display\">\n  <thead>\n    <tr>\n      <th>Date<\/th>\n      <th>Kabupaten<\/th>\n      <th>Enumerator<\/th>\n      <th>Assigned<\/th>\n      <th>Completed<\/th>\n      <th>Needs follow-up<\/th>\n    <\/tr>\n  <\/thead>\n<\/table>","options":{"pageLength":10,"lengthMenu":[10,25,50],"ordering":false,"scrollX":true,"columnDefs":[{"className":"dt-right","targets":[3,4,5]},{"name":"Date","targets":0},{"name":"Kabupaten","targets":1},{"name":"Enumerator","targets":2},{"name":"Assigned","targets":3},{"name":"Completed","targets":4},{"name":"Needs follow-up","targets":5}],"order":[],"autoWidth":false,"orderClasses":false,"orderCellsTop":true},"selection":{"mode":"multiple","selected":null,"target":"row","selectable":null}},"evals":[],"jsHooks":[]}</script>
```

:::
:::


## What each tracker tab is for

| Tracker tab | Use it to | Main fields |
|---|---|---|
| `Enumerator_Assignments` | Give each enumerator their approved daily list. | Date, enumerator, sample ID, village, subdistrict, and slot. |
| `Ongoing_Results` | Monitor progress and identify overdue work or non-response. | Assignment details, matched Kobo submission, and plain-language status. |
| `Reserve_Suggestions` | Review possible reserve candidates after a logged non-response. | Original sample, disposition, and up to two matching candidates. |

The three tabs are rewritten on every successful render. Do not edit the generated tabs directly; update the approved sample or Kobo record, revise the roster or dates in this page's hidden setup chunk, and render again. Keep respondent-level tracker access restricted to the team members who need it.

## How assignments and statuses are calculated

The main sample is sorted within each district by subdistrict key, village, cluster, address, and sample ID. Each round contains eight records: four assigned to the male enumerator slot and four to the female slot. Each enumerator slot has four assignments per round. The first round starts on `day1_date`, and subsequent rounds use the next calendar day. The roster must include both gender slots for every district, using the exact district labels from the sample.

The pipeline reads the main-survey sample ID from Kobo's `other_remarks` field, and the non-response sample ID from `original_sample_id`. The ID is expected to look like `KUPANG-CP-0004`. A matched completed interview is marked **Completed**. Otherwise, a matched non-response is shown for follow-up or as replacement approved. Other assignments are labeled before pilot, pilot/pre-main-fieldwork, overdue, scheduled today, or upcoming using the Jakarta date at render time.

Unmatched main-survey IDs are not included in completion counts. Check the sample ID in Kobo and the private `Ongoing_Results` tab if the summary seems low. Duplicate submissions for one ID retain the first row returned by Kobo; investigate duplicates in Kobo before making a final field decision.

## Checks before sharing the daily plan

- Confirm the refresh time and that the latest Kobo submissions are included.
- Check for assignments without an enumerator, which usually means district labels or roster entries do not match.
- Review overdue assignments and non-responses with the field supervisor.
- Confirm replacements against the approved sampling protocol before assigning a reserve.
- Remember that batches use calendar days and do not account for travel time, holidays, or enumerator availability.
- Keep respondent-level rows in the access-controlled tracker, not in screenshots or public copies of this page.

