---
layout: year_in_reading
title: My 2025 in books
year: "2025"
---

<%#
  Huw's copy goes around the inserts. The sentences below are placeholders
  that show how figures go into the text; rewrite or delete any of them.

  Inserts: wrapped :name, in an ERB output tag on a line of its own,
  where name is one of tiles, books_by_month, hours_by_month,
  listening_days, weekdays, in_progress, people, ratings.

  Figures: fact "path", in an ERB output tag, where path leads into
  src/_data/year_in_reading/2025.json, such as "reading.books_finished"
  or "listening.longest_streak.from".
%>

*Draft: Huw's introduction goes here.*

<%= wrapped :tiles %>

## Month by month

<%= wrapped :books_by_month %>

<%= wrapped :hours_by_month %>

## When I listened

<%= wrapped :listening_days %>

The longest run of listening days was <%= fact "listening.longest_streak.days" %> days, from <%= fact "listening.longest_streak.from" %> to <%= fact "listening.longest_streak.to" %>.
The biggest week, starting <%= fact "listening.biggest_week.week_of" %>, had <%= fact "listening.biggest_week.hours" %> hours.

<%= wrapped :weekdays %>

## How I read

A book took me <%= fact "reading.days_to_finish.median" %> days from start to finish, at the median.
The quickest was *<%= fact "reading.days_to_finish.quickest.title" %>*, in <%= fact "reading.days_to_finish.quickest.days" %> day, and the slowest *<%= fact "reading.days_to_finish.slowest.title" %>*, in <%= fact "reading.days_to_finish.slowest.days" %> days.

<%= wrapped :in_progress %>

## Who I read

<%= wrapped :people %>

<%= wrapped :ratings %>
