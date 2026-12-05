# discourse-automation-topic-with-date

A [discourse-automation](https://github.com/discourse/discourse/tree/main/plugins/automation) addon that adds a "Topic with Date" scriptable.

It creates a topic announcing a recurring event, a number of days before each occurrence, with a `{{date}}` placeholder for the event date and optional wiki support on the first post.

## Script fields

| Field             | Type     | Description                                                   |
|-------------------|----------|---------------------------------------------------------------|
| `title`           | text     | Topic title (supports `{{date}}` placeholder)                 |
| `body`            | post     | Topic body (supports `{{date}}` placeholder)                  |
| `category`        | category | Target category                                               |
| `tags`            | tags     | Optional tags                                                 |
| `wiki`            | boolean  | Make the first post a wiki                                    |
| `days_in_advance` | text     | Post the topic this many days before the event (default: `0`) |
| `date_format`     | text     | strftime format of `{{date}}` (default: `%d/%m/%Y`)           |

## Trigger

The script only works with its own `recurring_event` trigger, whose start date is the first event. discourse-automation's built-in `recurring` trigger can't be used: it always triggers on its own dates, so it can't post before the event, and its monthly frequency can't express "the 3rd Thursday".

| Field            | Type     | Description                                                                                  |
|------------------|----------|----------------------------------------------------------------------------------------------|
| `start_date`     | date     | The first event. Its weekday, occurrence in the month and time of day are those of every event |
| `repeats`        | choices  | Every N weeks, monthly on the same occurrence as the start date, or monthly on the last occurrence |
| `weeks_interval` | text     | N, only for "Every N weeks" (default: `1`)                                                   |
| `timezone`       | text     | IANA name, eg. `Europe/Paris`                                                                |

The weekday, the occurrence and the time of day are computed in the time zone, so the topic keeps the same local time across daylight saving changes. The topic can be posted in the month before the event, eg. 5 days before the 1st Monday.

Examples:

- Every 2 weeks on Thursday, announced 3 days before: start date on a Thursday, "Every N weeks", 2 weeks, `days_in_advance` 3
- The 3rd Thursday of each month, announced 3 days before: start date on a 3rd Thursday, "Monthly, same occurrence as the start date", `days_in_advance` 3

Saving is refused when the start date can't be the first event: a 5th occurrence with "same occurrence" (most months don't have one, use "last" instead), or a start date that isn't the last occurrence with "last".

## Installation

Add to your `app.yml` under the plugin clone commands:

```yaml
hooks:
  after_code:
    - exec:
        cd: $home/plugins
        cmd:
          - git clone https://github.com/acolab/discourse_automation_topic_with_date.git discourse_automation_topic_with_date
```

Then rebuild: `./launcher rebuild app`

For development, symlink into `plugins/`:

```
ln -s /path/to/discourse_automation_topic_with_date /path/to/discourse/plugins/
```

## Tests

The scheduling logic of `recurring_nth_weekday` has standalone specs that don't need a Discourse install:

```
nix develop -c bundle install
nix develop -c bundle exec rspec
```

## License

GPL-2.0 -- see [LICENSE](LICENSE).
