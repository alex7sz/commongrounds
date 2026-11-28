-- V2 added memberships.role defaulting to 'member'; make existing community creators admins.
UPDATE memberships m SET role = 'admin' FROM communities c WHERE c.id = m.community_id AND c.created_by = m.user_id;
