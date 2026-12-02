-- Smart Lab Manager: 004 lab logo (stored as a small data URL, resized in the browser)
alter table labs add column if not exists logo text;
