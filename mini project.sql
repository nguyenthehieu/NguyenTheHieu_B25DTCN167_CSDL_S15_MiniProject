DROP DATABASE IF EXISTS mini_social_network;
CREATE DATABASE mini_social_network;
USE mini_social_network;

-- bảng users
CREATE TABLE users (
    user_id INT PRIMARY KEY AUTO_INCREMENT,
    username VARCHAR(50) UNIQUE NOT NULL,
    password VARCHAR(255) NOT NULL,
    email VARCHAR(100) UNIQUE NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP
);

-- bảng posts
CREATE TABLE posts (
    post_id INT PRIMARY KEY AUTO_INCREMENT,
    user_id INT,
    content TEXT NOT NULL,
    like_count INT DEFAULT 0,
    comment_count INT DEFAULT 0,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,

    FOREIGN KEY (user_id)
    REFERENCES users(user_id)
);

-- fulltext search
CREATE FULLTEXT INDEX idx_posts_content
ON posts(content);

-- bảng comments
CREATE TABLE comments (
    comment_id INT PRIMARY KEY AUTO_INCREMENT,
    post_id INT,
    user_id INT,
    content TEXT NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,

    FOREIGN KEY (post_id)
    REFERENCES posts(post_id),

    FOREIGN KEY (user_id)
    REFERENCES users(user_id)
);

-- bảng likes
CREATE TABLE likes (
    like_id INT PRIMARY KEY AUTO_INCREMENT,
    user_id INT,
    post_id INT,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,

    UNIQUE(user_id, post_id),

    FOREIGN KEY (user_id)
    REFERENCES users(user_id),

    FOREIGN KEY (post_id)
    REFERENCES posts(post_id)
);

-- bảng friends
CREATE TABLE friends (
    friendship_id INT PRIMARY KEY AUTO_INCREMENT,
    user_id INT,
    friend_id INT,
    status VARCHAR(20) DEFAULT 'pending',
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,

    FOREIGN KEY (user_id)
    REFERENCES users(user_id),

    FOREIGN KEY (friend_id)
    REFERENCES users(user_id)
);

-- bảng log
CREATE TABLE post_logs (
    log_id INT PRIMARY KEY AUTO_INCREMENT,
    post_id INT,
    post_content TEXT,
    deleted_at DATETIME DEFAULT CURRENT_TIMESTAMP
);

-- users
INSERT INTO users(username, password, email)
VALUES
('alice', '123456', 'alice@gmail.com'),
('bob', '123456', 'bob@gmail.com'),
('charlie', '123456', 'charlie@gmail.com');

-- posts
INSERT INTO posts(user_id, content)
VALUES
(1, 'Hello from Alice'),
(2, 'Learning MySQL Trigger'),
(3, 'Database project is interesting');

-- likes
INSERT INTO likes(user_id, post_id)
VALUES
(2, 1),
(3, 1),
(1, 2);

-- comments
INSERT INTO comments(post_id, user_id, content)
VALUES
(1, 2, 'Nice post'),
(1, 3, 'Very good'),
(2, 1, 'Keep learning');

-- friends
INSERT INTO friends(user_id, friend_id, status)
VALUES
(1, 2, 'accepted'),
(1, 3, 'pending');

-- VIEW USER INFO
CREATE VIEW view_user_info AS
SELECT
    user_id,
    username,
    email,
    created_at
FROM users;

-- PROCEDURE ADD USER
DELIMITER $$
CREATE PROCEDURE sp_add_user(
    IN p_username VARCHAR(50),
    IN p_password VARCHAR(255),
    IN p_email VARCHAR(100)
)
BEGIN
    DECLARE v_count INT;
    SELECT COUNT(*)
    INTO v_count
    FROM users
    WHERE username = p_username
    OR email = p_email;

    IF v_count > 0 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Username or Email already exists';
    ELSE
        INSERT INTO users(username, password, email)
        VALUES(p_username, p_password, p_email);
    END IF;

END$$

DELIMITER ;

-- TRIGGER LIKE INSERT
DELIMITER //
CREATE TRIGGER tg_after_like_insert
AFTER INSERT ON likes
FOR EACH ROW
BEGIN
    UPDATE posts
    SET like_count = like_count + 1
    WHERE post_id = NEW.post_id;
END //
DELIMITER ;

-- TRIGGER LIKE DELETE
DELIMITER //
CREATE TRIGGER tg_after_like_delete
AFTER DELETE
ON likes
FOR EACH ROW
BEGIN
    UPDATE posts
    SET like_count =
        CASE
            WHEN like_count > 0 THEN like_count - 1
            ELSE 0
        END
    WHERE post_id = OLD.post_id;
END//

DELIMITER ;

-- TRIGGER COMMENT INSERT
DELIMITER //
CREATE TRIGGER tg_after_comment_insert
AFTER INSERT
ON comments
FOR EACH ROW
BEGIN
    UPDATE posts
    SET comment_count = comment_count + 1
    WHERE post_id = NEW.post_id;
END//
DELIMITER ;

-- TRIGGER COMMENT DELETE
DELIMITER //
CREATE TRIGGER tg_after_comment_delete
AFTER DELETE
ON comments
FOR EACH ROW
BEGIN
    UPDATE posts
    SET comment_count =
        CASE
            WHEN comment_count > 0 THEN comment_count - 1
            ELSE 0
        END
    WHERE post_id = OLD.post_id;
END//

DELIMITER ;

-- FRIEND VALIDATION TRIGGER
DELIMITER //
CREATE TRIGGER tg_before_friend_insert
BEFORE INSERT
ON friends
FOR EACH ROW
BEGIN
    DECLARE v_count INT;
    IF NEW.user_id = NEW.friend_id 
    THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cannot add yourself';
    END IF;
    
    SELECT COUNT(*)
    INTO v_count
    FROM friends
    WHERE user_id = NEW.user_id
    AND friend_id = NEW.friend_id;

    IF v_count > 0 
    THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Friendship already exists';
    END IF;

    SELECT COUNT(*)
    INTO v_count
    FROM friends
    WHERE user_id = NEW.friend_id
    AND friend_id = NEW.user_id;

    IF v_count > 0
	THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Reverse friendship already exists';
    END IF;

END$$

DELIMITER ;

-- ACTIVITY REPORT PROCEDURE
DELIMITER //
CREATE PROCEDURE sp_user_activity_report()
BEGIN
    SELECT
        u.user_id,
        u.username,
        COUNT(DISTINCT p.post_id) AS total_posts,
        COUNT(DISTINCT l.like_id) AS total_likes,
        COUNT(DISTINCT c.comment_id) AS total_comments
    FROM users u
    LEFT JOIN posts p ON u.user_id = p.user_id
    LEFT JOIN likes l ON u.user_id = l.user_id
    LEFT JOIN comments c ON u.user_id = c.user_id
    GROUP BY u.user_id, u.username;
    
END//
DELIMITER ;

-- DELETE USER TRANSACTION
DELIMITER //
CREATE PROCEDURE sp_delete_user(IN p_user_id INT)
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Delete user failed';
    END;

    START TRANSACTION;
    DELETE FROM likes
    WHERE user_id = p_user_id;
    
    DELETE FROM comments
    WHERE user_id = p_user_id;

    DELETE FROM friends
    WHERE user_id = p_user_id
    OR friend_id = p_user_id;

    DELETE FROM posts
    WHERE user_id = p_user_id;

    DELETE FROM users
    WHERE user_id = p_user_id;

    COMMIT;

END//

DELIMITER ;

-- AUDIT DELETE POST TRIGGER
DELIMITER //
CREATE TRIGGER tg_after_post_delete
AFTER DELETE ON posts
FOR EACH ROW
BEGIN
    INSERT INTO post_logs( post_id, post_content)
    VALUES(
        OLD.post_id,
        OLD.content
    );
END//
DELIMITER ;

-- TESTING
CALL sp_add_user(
    'david',
    '123456',
    'david@gmail.com'
);

CALL sp_user_activity_report();
CALL sp_delete_user(3);

SELECT * FROM view_user_info;
SELECT * FROM post_logs;
SHOW TRIGGERS;