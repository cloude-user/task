import sys
import valkey

r = valkey.Valkey(host=sys.argv[1], port=6379, ssl=True, decode_responses=True)
r.set("page:home", "<html>home</html>", ex=60)
print("GET page:home ", r.get("page:home"))
print("TTL page:home ", r.ttl("page:home"), "s")
print("INCR views:home", r.incr("views:home"))
r.hset("session:u42", mapping={"name": "Asha", "cart": "3"})
print("HGETALL session", r.hgetall("session:u42"))
r.zadd("leaderboard", {"asha": 120, "ravi": 95, "meera": 140})
print("TOP 2 players ", r.zrevrange("leaderboard", 0, 1, withscores=True))
