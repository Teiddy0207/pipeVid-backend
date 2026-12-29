BEGIN;

DROP INDEX IF EXISTS idx_watch_history_video_id;

ALTER TABLE comment_likes
    DROP CONSTRAINT IF EXISTS comment_likes_comment_id_fkey,
    DROP CONSTRAINT IF EXISTS comment_likes_user_id_fkey;
ALTER TABLE comments
    DROP CONSTRAINT IF EXISTS comments_parent_id_fkey,
    DROP CONSTRAINT IF EXISTS comments_user_id_fkey,
    DROP CONSTRAINT IF EXISTS comments_video_id_fkey;
ALTER TABLE follows
    DROP CONSTRAINT IF EXISTS follows_channel_id_fkey,
    DROP CONSTRAINT IF EXISTS follows_follower_id_fkey;
ALTER TABLE likes
    DROP CONSTRAINT IF EXISTS likes_user_id_fkey,
    DROP CONSTRAINT IF EXISTS likes_video_id_fkey;
ALTER TABLE live_chat_messages
    DROP CONSTRAINT IF EXISTS live_chat_messages_session_id_fkey,
    DROP CONSTRAINT IF EXISTS live_chat_messages_user_id_fkey;
ALTER TABLE live_session_stats
    DROP CONSTRAINT IF EXISTS live_session_stats_session_id_fkey;
ALTER TABLE live_session_viewers
    DROP CONSTRAINT IF EXISTS live_session_viewers_session_id_fkey;
ALTER TABLE live_sessions
    DROP CONSTRAINT IF EXISTS live_sessions_livestream_id_fkey,
    DROP CONSTRAINT IF EXISTS live_sessions_replay_video_id_fkey;
ALTER TABLE livestreams
    DROP CONSTRAINT IF EXISTS livestreams_user_id_fkey;
ALTER TABLE notifications
    DROP CONSTRAINT IF EXISTS notifications_sender_id_fkey,
    DROP CONSTRAINT IF EXISTS notifications_user_id_fkey;
ALTER TABLE post_likes
    DROP CONSTRAINT IF EXISTS post_likes_post_id_fkey,
    DROP CONSTRAINT IF EXISTS post_likes_user_id_fkey;
ALTER TABLE posts
    DROP CONSTRAINT IF EXISTS posts_user_id_fkey;
ALTER TABLE saved_videos
    DROP CONSTRAINT IF EXISTS saved_videos_user_id_fkey,
    DROP CONSTRAINT IF EXISTS saved_videos_video_id_fkey;
ALTER TABLE user_category_preferences
    DROP CONSTRAINT IF EXISTS user_category_preferences_user_id_fkey;
ALTER TABLE user_vocabulary
    DROP CONSTRAINT IF EXISTS user_vocabulary_user_id_fkey,
    DROP CONSTRAINT IF EXISTS user_vocabulary_video_id_fkey;
ALTER TABLE video_subtitles
    DROP CONSTRAINT IF EXISTS video_subtitles_video_id_fkey;
ALTER TABLE videos
    DROP CONSTRAINT IF EXISTS videos_user_id_fkey;
ALTER TABLE watch_history
    DROP CONSTRAINT IF EXISTS watch_history_user_id_fkey,
    DROP CONSTRAINT IF EXISTS watch_history_video_id_fkey;

ALTER TABLE videos
    ALTER COLUMN id TYPE VARCHAR(64) USING id::text,
    ALTER COLUMN user_id TYPE VARCHAR(64) USING user_id::text,
    ALTER COLUMN current_job_id TYPE VARCHAR(64) USING current_job_id::text;
ALTER TABLE livestreams
    ALTER COLUMN id TYPE VARCHAR(64) USING id::text,
    ALTER COLUMN user_id TYPE VARCHAR(64) USING user_id::text;
ALTER TABLE live_sessions
    ALTER COLUMN id TYPE VARCHAR(64) USING id::text,
    ALTER COLUMN livestream_id TYPE VARCHAR(64) USING livestream_id::text,
    ALTER COLUMN replay_video_id TYPE VARCHAR(64) USING replay_video_id::text;
ALTER TABLE live_chat_messages
    ALTER COLUMN session_id TYPE VARCHAR(64) USING session_id::text,
    ALTER COLUMN user_id TYPE VARCHAR(64) USING user_id::text;
ALTER TABLE live_session_stats
    ALTER COLUMN session_id TYPE VARCHAR(64) USING session_id::text;
ALTER TABLE live_session_viewers
    ALTER COLUMN session_id TYPE VARCHAR(64) USING session_id::text;
ALTER TABLE comments
    ALTER COLUMN id TYPE VARCHAR(64) USING id::text,
    ALTER COLUMN video_id TYPE VARCHAR(64) USING video_id::text,
    ALTER COLUMN user_id TYPE VARCHAR(64) USING user_id::text,
    ALTER COLUMN parent_id TYPE VARCHAR(64) USING parent_id::text;
ALTER TABLE comment_likes
    ALTER COLUMN id TYPE VARCHAR(64) USING id::text,
    ALTER COLUMN comment_id TYPE VARCHAR(64) USING comment_id::text,
    ALTER COLUMN user_id TYPE VARCHAR(64) USING user_id::text;
ALTER TABLE likes
    ALTER COLUMN id TYPE VARCHAR(64) USING id::text,
    ALTER COLUMN video_id TYPE VARCHAR(64) USING video_id::text,
    ALTER COLUMN user_id TYPE VARCHAR(64) USING user_id::text;
ALTER TABLE saved_videos
    ALTER COLUMN id TYPE VARCHAR(64) USING id::text,
    ALTER COLUMN video_id TYPE VARCHAR(64) USING video_id::text,
    ALTER COLUMN user_id TYPE VARCHAR(64) USING user_id::text;
ALTER TABLE watch_history
    ALTER COLUMN user_id TYPE VARCHAR(64) USING user_id::text,
    ALTER COLUMN video_id TYPE VARCHAR(64) USING video_id::text;
ALTER TABLE video_subtitles
    ALTER COLUMN id TYPE VARCHAR(64) USING id::text,
    ALTER COLUMN video_id TYPE VARCHAR(64) USING video_id::text;
ALTER TABLE follows
    ALTER COLUMN follower_id TYPE VARCHAR(64) USING follower_id::text,
    ALTER COLUMN channel_id TYPE VARCHAR(64) USING channel_id::text;
ALTER TABLE notifications
    ALTER COLUMN id TYPE VARCHAR(64) USING id::text,
    ALTER COLUMN user_id TYPE VARCHAR(64) USING user_id::text,
    ALTER COLUMN sender_id TYPE VARCHAR(64) USING sender_id::text;
ALTER TABLE user_category_preferences
    ALTER COLUMN user_id TYPE VARCHAR(64) USING user_id::text;
ALTER TABLE user_vocabulary
    ALTER COLUMN id TYPE VARCHAR(64) USING id::text,
    ALTER COLUMN user_id TYPE VARCHAR(64) USING user_id::text,
    ALTER COLUMN video_id TYPE VARCHAR(64) USING video_id::text;
ALTER TABLE posts
    ALTER COLUMN id TYPE VARCHAR(64) USING id::text,
    ALTER COLUMN user_id TYPE VARCHAR(64) USING user_id::text;
ALTER TABLE post_likes
    ALTER COLUMN id TYPE VARCHAR(64) USING id::text,
    ALTER COLUMN post_id TYPE VARCHAR(64) USING post_id::text,
    ALTER COLUMN user_id TYPE VARCHAR(64) USING user_id::text;
ALTER TABLE processed_webhooks
    ALTER COLUMN job_id TYPE VARCHAR(64) USING job_id::text,
    ALTER COLUMN video_id TYPE VARCHAR(64) USING video_id::text;
ALTER TABLE view_sync_batches
    ALTER COLUMN batch_id TYPE VARCHAR(64) USING batch_id::text;

UPDATE live_chat_messages SET user_id = '' WHERE user_id IS NULL;
ALTER TABLE live_chat_messages ALTER COLUMN user_id SET DEFAULT '', ALTER COLUMN user_id SET NOT NULL;
UPDATE notifications SET sender_id = '' WHERE sender_id IS NULL;
ALTER TABLE notifications ALTER COLUMN sender_id SET DEFAULT '', ALTER COLUMN sender_id SET NOT NULL;
UPDATE user_vocabulary SET video_id = '' WHERE video_id IS NULL;
ALTER TABLE user_vocabulary ALTER COLUMN video_id SET DEFAULT '', ALTER COLUMN video_id SET NOT NULL;

ALTER TABLE comments
    ADD CONSTRAINT comments_parent_id_fkey FOREIGN KEY (parent_id) REFERENCES comments(id) ON DELETE CASCADE;
ALTER TABLE post_likes
    ADD CONSTRAINT post_likes_post_id_fkey FOREIGN KEY (post_id) REFERENCES posts(id) ON DELETE CASCADE;
ALTER TABLE live_sessions
    ADD CONSTRAINT live_sessions_livestream_id_fkey FOREIGN KEY (livestream_id) REFERENCES livestreams(id) ON DELETE CASCADE,
    ADD CONSTRAINT live_sessions_replay_video_id_fkey FOREIGN KEY (replay_video_id) REFERENCES videos(id) ON DELETE SET NULL;
ALTER TABLE live_chat_messages
    ADD CONSTRAINT live_chat_messages_session_id_fkey FOREIGN KEY (session_id) REFERENCES live_sessions(id) ON DELETE CASCADE;
ALTER TABLE live_session_stats
    ADD CONSTRAINT live_session_stats_session_id_fkey FOREIGN KEY (session_id) REFERENCES live_sessions(id) ON DELETE CASCADE;
ALTER TABLE live_session_viewers
    ADD CONSTRAINT live_session_viewers_session_id_fkey FOREIGN KEY (session_id) REFERENCES live_sessions(id) ON DELETE CASCADE;

COMMIT;
