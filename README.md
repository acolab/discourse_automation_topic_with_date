# discourse-automation-topic-with-date

A [discourse-automation](https://github.com/discourse/discourse/tree/main/plugins/automation) addon that adds a "Topic with Date" scriptable.

It creates a topic with a computed `{{date}}` placeholder and optional wiki support on the first post.

## Fields

| Field         | Type     | Description                                        |
|---------------|----------|----------------------------------------------------|
| `title`       | text     | Topic title (supports `{{date}}` placeholder)      |
| `body`        | post     | Topic body (supports `{{date}}` placeholder)       |
| `category`    | category | Target category                                    |
| `tags`        | tags     | Optional tags                                      |
| `wiki`        | boolean  | Make the first post a wiki                         |
| `date_offset` | text     | Days to add to today for `{{date}}` (default: `0`) |
| `date_format` | text     | strftime format (default: `%d/%m/%Y`)              |

## Triggers

- `recurring` -- for periodic topic creation (every N minutes/hours/days/weeks/months/years)
- `point_in_time` -- for one-off scheduled creation
- `recurring_nth_weekday` -- for monthly creation on a specific occurrence of a weekday (eg. "the 3rd Tuesday of every month"), which `recurring`'s monthly frequency cannot express since it only repeats on the same day-of-month as the start date
  - Fields: start date (its time of day is used as the trigger time), occurrence (first to fourth, or last), day of week, and time zone (IANA name, eg. `Europe/Paris`)
  - The occurrence and the time of day are computed in the time zone, so the topic keeps the same local time across daylight saving changes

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
