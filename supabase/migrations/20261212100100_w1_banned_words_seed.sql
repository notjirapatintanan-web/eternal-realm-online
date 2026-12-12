-- Moderation seed: words not allowed inside character names (substring match, lower case).
-- Reserved staff names + a starter profanity list (English / Thai). Very short words that occur inside
-- normal words (e.g. Thai "หี" in "หีบ", English "rape" in "grape") are left out to avoid false positives.
-- Extend in the SQL editor:
--   insert into private.banned_words (word) values ('...') on conflict do nothing;
insert into private.banned_words (word) values
  ('admin'), ('gamemaster'), ('moderator'), ('support'), ('system'), ('server'),
  ('แอดมิน'), ('ผู้ดูแล'), ('ทีมงาน'),
  ('fuck'), ('shit'), ('bitch'), ('cunt'), ('dick'), ('pussy'), ('whore'), ('slut'),
  ('nigger'), ('nigga'), ('faggot'), ('retard'), ('nazi'), ('hitler'),
  ('เหี้ย'), ('สัส'), ('ควย'), ('เย็ด'), ('แตด'), ('ระยำ'), ('ชาติหมา'), ('อีดอก'), ('กะหรี่'), ('มึง')
on conflict do nothing;
