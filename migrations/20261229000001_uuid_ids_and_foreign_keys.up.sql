-- Every ID the backend generates is a UUID, but only users and refresh_tokens
-- stored it as one; the rest used varchar(64), so most links could not have (and
-- did not have) a foreign key. Convert the ID columns to uuid and declare the
-- missing foreign keys.
BEGIN;

-- Videos and channels own files in object storage, so one with a bad ID or
-- without an owner is not deleted silently: stop, change nothing, let a person
-- decide.
DO $$
DECLARE
    v BIGINT;
    l BIGINT;
BEGIN
    SELECT COUNT(*) INTO v FROM videos x WHERE x.id !~ '^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$'
        OR NOT EXISTS (SELECT 1 FROM users u WHERE u.id::text = x.user_id);
    SELECT COUNT(*) INTO l FROM livestreams x WHERE x.id !~ '^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$'
        OR NOT EXISTS (SELECT 1 FROM users u WHERE u.id::text = x.user_id);
    IF v > 0 OR l > 0 THEN
        RAISE EXCEPTION 'uuid ids: % videos and % livestreams have a non-UUID id or no owner; fix them first', v, l;
    END IF;
END $$;

-- Rows whose video, comment or account is gone: nothing can show them anymore.
DELETE FROM comments x WHERE NOT EXISTS (SELECT 1 FROM videos p WHERE p.id = x.video_id)
    OR NOT EXISTS (SELECT 1 FROM users p WHERE p.id::text = x.user_id);
DELETE FROM comment_likes x WHERE NOT EXISTS (SELECT 1 FROM comments p WHERE p.id = x.comment_id)
    OR NOT EXISTS (SELECT 1 FROM users p WHERE p.id::text = x.user_id);
DELETE FROM likes x WHERE NOT EXISTS (SELECT 1 FROM videos p WHERE p.id = x.video_id)
    OR NOT EXISTS (SELECT 1 FROM users p WHERE p.id::text = x.user_id);
DELETE FROM saved_videos x WHERE NOT EXISTS (SELECT 1 FROM videos p WHERE p.id = x.video_id)
    OR NOT EXISTS (SELECT 1 FROM users p WHERE p.id::text = x.user_id);
DELETE FROM watch_history x WHERE NOT EXISTS (SELECT 1 FROM videos p WHERE p.id = x.video_id)
    OR NOT EXISTS (SELECT 1 FROM users p WHERE p.id::text = x.user_id);
DELETE FROM video_subtitles x WHERE NOT EXISTS (SELECT 1 FROM videos p WHERE p.id = x.video_id);
DELETE FROM follows x WHERE NOT EXISTS (SELECT 1 FROM users p WHERE p.id::text = x.follower_id)
    OR NOT EXISTS (SELECT 1 FROM users p WHERE p.id::text = x.channel_id);
DELETE FROM notifications x WHERE NOT EXISTS (SELECT 1 FROM users p WHERE p.id::text = x.user_id);
DELETE FROM user_category_preferences x WHERE NOT EXISTS (SELECT 1 FROM users p WHERE p.id::text = x.user_id);
DELETE FROM user_vocabulary x WHERE NOT EXISTS (SELECT 1 FROM users p WHERE p.id::text = x.user_id);
DELETE FROM posts x WHERE NOT EXISTS (SELECT 1 FROM users p WHERE p.id::text = x.user_id);
DELETE FROM post_likes x WHERE NOT EXISTS (SELECT 1 FROM users p WHERE p.id::text = x.user_id)
    OR NOT EXISTS (SELECT 1 FROM posts p WHERE p.id = x.post_id);

-- '' meant "no account/video"; that is NULL now.
ALTER TABLE live_chat_messages ALTER COLUMN user_id DROP DEFAULT, ALTER COLUMN user_id DROP NOT NULL;
UPDATE live_chat_messages x SET user_id = NULL WHERE NOT EXISTS (SELECT 1 FROM users p WHERE p.id::text = x.user_id);
ALTER TABLE notifications ALTER COLUMN sender_id DROP DEFAULT, ALTER COLUMN sender_id DROP NOT NULL;
UPDATE notifications x SET sender_id = NULL WHERE NOT EXISTS (SELECT 1 FROM users p WHERE p.id::text = x.sender_id);
ALTER TABLE user_vocabulary ALTER COLUMN video_id DROP DEFAULT, ALTER COLUMN video_id DROP NOT NULL;
UPDATE user_vocabulary x SET video_id = NULL WHERE NOT EXISTS (SELECT 1 FROM videos p WHERE p.id = x.video_id);

-- A foreign key needs both sides to change type: drop the existing ones first.
ALTER TABLE comments
    DROP CONSTRAINT IF EXISTS comments_parent_id_fkey;
ALTER TABLE post_likes
    DROP CONSTRAINT IF EXISTS post_likes_post_id_fkey;
ALTER TABLE live_sessions
    DROP CONSTRAINT IF EXISTS live_sessions_livestream_id_fkey,
    DROP CONSTRAINT IF EXISTS live_sessions_replay_video_id_fkey;
ALTER TABLE live_chat_messages
    DROP CONSTRAINT IF EXISTS live_chat_messages_session_id_fkey;
ALTER TABLE live_session_stats
    DROP CONSTRAINT IF EXISTS live_session_stats_session_id_fkey;
ALTER TABLE live_session_viewers
    DROP CONSTRAINT IF EXISTS live_session_viewers_session_id_fkey;

-- Row IDs nothing points at may be from an older format: give those a new UUID.
ALTER TABLE videos
    ALTER COLUMN id TYPE UUID USING id::uuid,
    ALTER COLUMN user_id TYPE UUID USING user_id::uuid,
    ALTER COLUMN current_job_id TYPE UUID USING current_job_id::uuid;
ALTER TABLE livestreams
    ALTER COLUMN id TYPE UUID USING id::uuid,
    ALTER COLUMN user_id TYPE UUID USING user_id::uuid;
ALTER TABLE live_sessions
    ALTER COLUMN id TYPE UUID USING id::uuid,
    ALTER COLUMN livestream_id TYPE UUID USING livestream_id::uuid,
    ALTER COLUMN replay_video_id TYPE UUID USING replay_video_id::uuid;
ALTER TABLE live_chat_messages
    ALTER COLUMN session_id TYPE UUID USING session_id::uuid,
    ALTER COLUMN user_id TYPE UUID USING user_id::uuid;
ALTER TABLE live_session_stats
    ALTER COLUMN session_id TYPE UUID USING session_id::uuid;
ALTER TABLE live_session_viewers
    ALTER COLUMN session_id TYPE UUID USING session_id::uuid;
ALTER TABLE comments
    ALTER COLUMN id TYPE UUID USING id::uuid,
    ALTER COLUMN video_id TYPE UUID USING video_id::uuid,
    ALTER COLUMN user_id TYPE UUID USING user_id::uuid,
    ALTER COLUMN parent_id TYPE UUID USING parent_id::uuid;
ALTER TABLE comment_likes
    ALTER COLUMN id TYPE UUID USING CASE WHEN id ~ '^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$' THEN id::uuid ELSE gen_random_uuid() END,
    ALTER COLUMN comment_id TYPE UUID USING comment_id::uuid,
    ALTER COLUMN user_id TYPE UUID USING user_id::uuid;
ALTER TABLE likes
    ALTER COLUMN id TYPE UUID USING CASE WHEN id ~ '^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$' THEN id::uuid ELSE gen_random_uuid() END,
    ALTER COLUMN video_id TYPE UUID USING video_id::uuid,
    ALTER COLUMN user_id TYPE UUID USING user_id::uuid;
ALTER TABLE saved_videos
    ALTER COLUMN id TYPE UUID USING CASE WHEN id ~ '^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$' THEN id::uuid ELSE gen_random_uuid() END,
    ALTER COLUMN video_id TYPE UUID USING video_id::uuid,
    ALTER COLUMN user_id TYPE UUID USING user_id::uuid;
ALTER TABLE watch_history
    ALTER COLUMN user_id TYPE UUID USING user_id::uuid,
    ALTER COLUMN video_id TYPE UUID USING video_id::uuid;
ALTER TABLE video_subtitles
    ALTER COLUMN id TYPE UUID USING CASE WHEN id ~ '^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$' THEN id::uuid ELSE gen_random_uuid() END,
    ALTER COLUMN video_id TYPE UUID USING video_id::uuid;
ALTER TABLE follows
    ALTER COLUMN follower_id TYPE UUID USING follower_id::uuid,
    ALTER COLUMN channel_id TYPE UUID USING channel_id::uuid;
ALTER TABLE notifications
    ALTER COLUMN id TYPE UUID USING CASE WHEN id ~ '^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$' THEN id::uuid ELSE gen_random_uuid() END,
    ALTER COLUMN user_id TYPE UUID USING user_id::uuid,
    ALTER COLUMN sender_id TYPE UUID USING sender_id::uuid;
ALTER TABLE user_category_preferences
    ALTER COLUMN user_id TYPE UUID USING user_id::uuid;
ALTER TABLE user_vocabulary
    ALTER COLUMN id TYPE UUID USING CASE WHEN id ~ '^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$' THEN id::uuid ELSE gen_random_uuid() END,
    ALTER COLUMN user_id TYPE UUID USING user_id::uuid,
    ALTER COLUMN video_id TYPE UUID USING video_id::uuid;
ALTER TABLE posts
    ALTER COLUMN id TYPE UUID USING id::uuid,
    ALTER COLUMN user_id TYPE UUID USING user_id::uuid;
ALTER TABLE post_likes
    ALTER COLUMN id TYPE UUID USING CASE WHEN id ~ '^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$' THEN id::uuid ELSE gen_random_uuid() END,
    ALTER COLUMN post_id TYPE UUID USING post_id::uuid,
    ALTER COLUMN user_id TYPE UUID USING user_id::uuid;
ALTER TABLE processed_webhooks
    ALTER COLUMN job_id TYPE UUID USING job_id::uuid,
    ALTER COLUMN video_id TYPE UUID USING video_id::uuid;
ALTER TABLE view_sync_batches
    ALTER COLUMN batch_id TYPE UUID USING batch_id::uuid;

-- Deleting an account that still owns videos or a channel is refused, because
-- their files must be cleaned up first; interactions go with their parent.
ALTER TABLE comment_likes
    ADD CONSTRAINT comment_likes_comment_id_fkey FOREIGN KEY (comment_id) REFERENCES comments(id) ON DELETE CASCADE,
    ADD CONSTRAINT comment_likes_user_id_fkey FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE;
ALTER TABLE comments
    ADD CONSTRAINT comments_parent_id_fkey FOREIGN KEY (parent_id) REFERENCES comments(id) ON DELETE CASCADE,
    ADD CONSTRAINT comments_video_id_fkey FOREIGN KEY (video_id) REFERENCES videos(id) ON DELETE CASCADE,
    ADD CONSTRAINT comments_user_id_fkey FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE;
ALTER TABLE follows
    ADD CONSTRAINT follows_follower_id_fkey FOREIGN KEY (follower_id) REFERENCES users(id) ON DELETE CASCADE,
    ADD CONSTRAINT follows_channel_id_fkey FOREIGN KEY (channel_id) REFERENCES users(id) ON DELETE CASCADE;
ALTER TABLE likes
    ADD CONSTRAINT likes_video_id_fkey FOREIGN KEY (video_id) REFERENCES videos(id) ON DELETE CASCADE,
    ADD CONSTRAINT likes_user_id_fkey FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE;
ALTER TABLE live_chat_messages
    ADD CONSTRAINT live_chat_messages_session_id_fkey FOREIGN KEY (session_id) REFERENCES live_sessions(id) ON DELETE CASCADE,
    ADD CONSTRAINT live_chat_messages_user_id_fkey FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE SET NULL;
ALTER TABLE live_session_stats
    ADD CONSTRAINT live_session_stats_session_id_fkey FOREIGN KEY (session_id) REFERENCES live_sessions(id) ON DELETE CASCADE;
ALTER TABLE live_session_viewers
    ADD CONSTRAINT live_session_viewers_session_id_fkey FOREIGN KEY (session_id) REFERENCES live_sessions(id) ON DELETE CASCADE;
ALTER TABLE live_sessions
    ADD CONSTRAINT live_sessions_livestream_id_fkey FOREIGN KEY (livestream_id) REFERENCES livestreams(id) ON DELETE CASCADE,
    ADD CONSTRAINT live_sessions_replay_video_id_fkey FOREIGN KEY (replay_video_id) REFERENCES videos(id) ON DELETE SET NULL;
ALTER TABLE livestreams
    ADD CONSTRAINT livestreams_user_id_fkey FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE RESTRICT;
ALTER TABLE notifications
    ADD CONSTRAINT notifications_user_id_fkey FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
    ADD CONSTRAINT notifications_sender_id_fkey FOREIGN KEY (sender_id) REFERENCES users(id) ON DELETE SET NULL;
ALTER TABLE post_likes
    ADD CONSTRAINT post_likes_post_id_fkey FOREIGN KEY (post_id) REFERENCES posts(id) ON DELETE CASCADE,
    ADD CONSTRAINT post_likes_user_id_fkey FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE;
ALTER TABLE posts
    ADD CONSTRAINT posts_user_id_fkey FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE;
ALTER TABLE saved_videos
    ADD CONSTRAINT saved_videos_video_id_fkey FOREIGN KEY (video_id) REFERENCES videos(id) ON DELETE CASCADE,
    ADD CONSTRAINT saved_videos_user_id_fkey FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE;
ALTER TABLE user_category_preferences
    ADD CONSTRAINT user_category_preferences_user_id_fkey FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE;
ALTER TABLE user_vocabulary
    ADD CONSTRAINT user_vocabulary_user_id_fkey FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
    ADD CONSTRAINT user_vocabulary_video_id_fkey FOREIGN KEY (video_id) REFERENCES videos(id) ON DELETE SET NULL;
ALTER TABLE video_subtitles
    ADD CONSTRAINT video_subtitles_video_id_fkey FOREIGN KEY (video_id) REFERENCES videos(id) ON DELETE CASCADE;
ALTER TABLE videos
    ADD CONSTRAINT videos_user_id_fkey FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE RESTRICT;
ALTER TABLE watch_history
    ADD CONSTRAINT watch_history_video_id_fkey FOREIGN KEY (video_id) REFERENCES videos(id) ON DELETE CASCADE,
    ADD CONSTRAINT watch_history_user_id_fkey FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE;

-- The primary key starts with user_id, so deleting a video would scan the table.
CREATE INDEX IF NOT EXISTS idx_watch_history_video_id ON watch_history(video_id);

-- Left as is on purpose: processed_webhooks.video_id has no foreign key (the log
-- outlives the video); event_id is a Redis Stream ID, worker_id a host name and
-- live_session_viewers.identity may be an anonymous browser: none is a UUID.

COMMIT;
