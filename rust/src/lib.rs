use chrono::{Local, Utc};
use rusqlite::{Connection, OptionalExtension};
use serde::{Deserialize, Serialize};
use serde_json::{Value as V, json};
use std::{
    ffi::{CStr, CString, c_char},
    sync::Mutex,
    time::{Duration, Instant},
};
type Result<T> = std::result::Result<T, Box<dyn std::error::Error>>;
#[derive(Default, Serialize, Deserialize, Clone)]
struct State {
    #[serde(default)]
    projects: Vec<V>,
    tasks: Vec<V>,
    records: Vec<V>,
    active: V,
    settings: V,
    queue: Vec<V>,
    last: i64,
    round: u32,
}
struct Core {
    db: Connection,
    s: State,
    clock: Instant,
    save: Instant,
}
static CORE: Mutex<Option<Core>> = Mutex::new(None);
fn now() -> i64 {
    Utc::now().timestamp_millis()
}
fn num(v: &V) -> i64 {
    v.as_i64().unwrap_or(0)
}
fn today() -> String {
    Local::now().format("%Y-%m-%d").to_string()
}
fn data_dir() -> Result<std::path::PathBuf> {
    use std::path::PathBuf;
    #[cfg(target_os = "windows")]
    let base = PathBuf::from(std::env::var("LOCALAPPDATA")?);
    #[cfg(target_os = "macos")]
    let base = PathBuf::from(std::env::var("HOME")?).join("Library/Application Support");
    #[cfg(target_os = "linux")]
    let base = match std::env::var_os("XDG_DATA_HOME").map(PathBuf::from) {
        Some(dir) if dir.is_absolute() => dir,
        _ => PathBuf::from(std::env::var("HOME")?).join(".local/share"),
    };
    Ok(base.join("PomoFlux"))
}

impl Core {
    fn open() -> Result<Self> {
        let dir = data_dir()?;
        std::fs::create_dir_all(&dir)?;
        let db = Connection::open(dir.join("data.sqlite"))?;
        db.execute_batch("PRAGMA journal_mode=WAL; CREATE TABLE IF NOT EXISTS app(id INTEGER PRIMARY KEY,data TEXT); PRAGMA user_version=1;")?;
        let raw: Option<String> = db
            .query_row("SELECT data FROM app WHERE id=1", [], |r| r.get(0))
            .optional()?;
        let mut s: State = if let Some(data) = raw {
            serde_json::from_str(&data)?
        } else {
            State{settings:json!({"focus":25,"short":5,"long":15,"theme":0,"sound":true,"notify":true,"tray":false}),tasks:[("数列极限与收敛性","数学一",50),("进程与线程复习","操作系统",45),("阅读理解专项练习","英语",30),("整理线性代数笔记","数学一",25)].iter().enumerate().map(|(i,(title,p,m))|json!({"id":format!("sample{i}"),"title":title,"project":p,"minutes":m,"date":today(),"done":false})).collect(),..Default::default()}
        };
        if !s.active.is_null() {
            s.active["paused"] = json!(true);
        }
        let c = Self {
            db,
            s,
            clock: Instant::now(),
            save: Instant::now(),
        };
        c.persist()?;
        Ok(c)
    }
    fn persist(&self) -> Result<()> {
        self.db.execute(
            "INSERT OR REPLACE INTO app VALUES(1,?1)",
            [serde_json::to_string(&self.s)?],
        )?;
        Ok(())
    }
}
impl State {
    fn advance(&mut self, delta: i64, end: i64) -> bool {
        let a = &mut self.active;
        if a.is_null() || a["paused"] == true {
            return false;
        }
        if delta > 5000 {
            a["paused"] = json!(true);
            return false;
        }
        let limit = num(&a["limit"]);
        let old = num(&a["ms"]);
        let d = if limit > 0 {
            delta.min(limit - old)
        } else {
            delta
        };
        a["ms"] = json!(old + d);
        let parts = a["parts"].as_array_mut().unwrap();
        if let Some(last) = parts
            .last_mut()
            .filter(|p| (num(&p[1]) - end + delta).abs() < 50)
        {
            last[1] = json!(end);
            last[2] = json!(num(&last[2]) + d);
        } else {
            parts.push(json!([end - delta, end, d]));
        }
        limit > 0 && old + d >= limit
    }
    fn finish(&mut self) -> String {
        let a = self.active.take();
        if a["rest"] == true {
            return "rest".into();
        }
        if num(&a["ms"]) >= 1000 {
            if num(&a["limit"]) > 0 && a["ms"] == a["limit"] {
                self.round += 1;
            }
            self.records.insert(0, a);
        }
        "focus".into()
    }
    fn act(&mut self, q: &V) -> String {
        let id = &q["id"];
        match q["op"].as_str().unwrap_or("") {
            "start" if self.active.is_null() => {
                self.active = json!({"id":now(),"task":q["task"],"limit":q["limit"],"rest":q["rest"],"ms":0,"parts":[],"paused":false})
            }
            "shutdown" if !self.active.is_null() => {
                self.active["paused"] = json!(true);
            }
            "pause" if !self.active.is_null() => {
                self.active["paused"] = json!(self.active["paused"] != true)
            }
            "end" if !self.active.is_null() => return self.finish(),
            "drop" => self.active = V::Null,
            "settings" => self.settings = q["value"].clone(),
            "add" => self.tasks.insert(0, q["task"].clone()),
            "delete" => self.tasks.retain(|t| t["id"] != *id || t["remote"] == true),
            "clear" => self
                .tasks
                .retain(|t| !t["id"].as_str().unwrap_or("").starts_with("sample")),
            "logout" => {
                self.projects.clear();
                self.tasks.retain(|t| t["remote"] != true);
                self.queue.clear();
                self.last = 0;
            }
            "toggle" => {
                if let Some(t) = self.tasks.iter_mut().find(|t| t["id"] == *id) {
                    t["done"] = json!(t["done"] != true);
                    if t["remote"] == true {
                        self.queue
                            .push(json!({"id":id,"done":t["done"],"key":now(),"due":t["date"]}));
                    }
                }
            }
            "remove" => self.records.retain(|r| r["id"] != *id),
            "edit" => {
                if let Some(r) = self.records.iter_mut().find(|r| r["id"] == *id) {
                    let start = num(&r["parts"][0][0]);
                    let ms = num(&q["ms"]);
                    r["ms"] = json!(ms);
                    r["parts"] = json!([[start, start + ms, ms]]);
                }
            }
            "local_project" => {
                if let Some(name) = q["name"].as_str() {
                    for task in &mut self.tasks {
                        if task["remote"] != true && task["project"] == q["old"] {
                            task["project"] = json!(name);
                        }
                    }
                } else {
                    self.tasks
                        .retain(|t| t["remote"] == true || t["project"] != q["old"]);
                }
            }
            "project_applied" => {
                if let Some(name) = q["name"].as_str() {
                    for p in &mut self.projects {
                        if p["id"] == *id {
                            p["name"] = json!(name);
                        }
                    }
                    for t in &mut self.tasks {
                        if t["projectId"] == *id {
                            t["project"] = json!(name);
                        }
                    }
                } else {
                    self.projects.retain(|p| p["id"] != *id);
                    self.tasks.retain(|t| t["projectId"] != *id);
                }
            }
            "merge" => {
                let fresh = q["tasks"].as_array().unwrap();
                self.tasks.retain(|t| {
                    t["remote"] != true
                        || (t["done"] == true && !fresh.iter().any(|f| f["id"] == t["id"]))
                });
                self.tasks.extend(fresh.clone());
                if let Some(projects) = q["projects"].as_array() {
                    self.projects = projects
                        .iter()
                        .filter(|p| {
                            self.tasks
                                .iter()
                                .any(|t| t["remote"] == true && t["projectId"] == p["id"])
                        })
                        .cloned()
                        .collect();
                } else {
                    self.projects.retain(|p| {
                        self.tasks
                            .iter()
                            .any(|t| t["remote"] == true && t["projectId"] == p["id"])
                    });
                }
                self.last = now();
            }
            "ack" => self.queue.retain(|x| x != &q["item"]),
            _ => {}
        }
        String::new()
    }
}
fn dispatch(q: V) -> Result<V> {
    if q["op"] == "sync" || q["op"] == "remote_project" {
        return sync(&q);
    }
    let mut lock = CORE.lock().unwrap();
    if lock.is_none() {
        *lock = Some(Core::open()?);
    }
    let c = lock.as_mut().unwrap();
    if q["op"] == "ack" {
        c.s.act(&q);
        c.persist()?;
        return Ok(V::Null);
    }
    let elapsed = c.clock.elapsed();
    c.clock += Duration::from_millis(elapsed.as_millis() as u64);
    let ended = c.s.advance(elapsed.as_millis() as i64, now());
    let event = if ended {
        let event = c.s.finish();
        if matches!(
            q["op"].as_str(),
            Some(
                "merge"
                    | "local_project"
                    | "project_applied"
                    | "toggle"
                    | "settings"
                    | "add"
                    | "logout"
                    | "clear"
                    | "delete"
                    | "remove"
                    | "edit"
            )
        ) {
            c.s.act(&q);
        }
        event
    } else {
        c.s.act(&q)
    };
    let tick = q["op"] == "tick";
    if !tick || ended || (!c.s.active.is_null() && c.save.elapsed().as_secs() >= 3) {
        c.persist()?;
        c.save = Instant::now();
    }
    if tick && !ended {
        return Ok(json!({"active":c.s.active}));
    }
    let mut out = serde_json::to_value(&c.s)?;
    out["event"] = json!(event);
    Ok(out)
}
fn sync(q: &V) -> Result<V> {
    let client = reqwest::blocking::Client::builder()
        .timeout(Duration::from_secs(18))
        .build()?;
    let token = q["token"].as_str().ok_or("缺少令牌")?;
    let base = "https://api.todoist.com/api/v1";
    if q["op"] == "remote_project" {
        let id = q["id"]
            .as_str()
            .filter(|s| {
                !s.is_empty()
                    && s.bytes()
                        .all(|b| b.is_ascii_alphanumeric() || b == b'-' || b == b'_')
            })
            .ok_or("项目 ID 无效")?;
        let url = format!("{base}/projects/{id}");
        let current: V = client
            .get(&url)
            .bearer_auth(token)
            .send()?
            .error_for_status()?
            .json()?;
        if current["name"] != q["old"]
            || current["inbox_project"] == true
            || current["is_inbox_project"] == true
            || current["is_inbox"] == true
        {
            return Err("项目已变更或为收件箱，请刷新后重试".into());
        }
        let request = match q["action"].as_str() {
            Some("rename") if q["name"].as_str().is_some_and(|s| !s.trim().is_empty()) => {
                client.post(&url).json(&json!({"name":q["name"]}))
            }
            Some("delete") => client.delete(&url),
            _ => return Err("不支持的项目操作".into()),
        };
        request.bearer_auth(token).send()?.error_for_status()?;
        return Ok(json!({"success":true}));
    }
    let get = |path: &str| -> Result<Vec<V>> {
        let mut rows = vec![];
        let mut cursor = V::Null;
        loop {
            let mut req = client.get(format!("{base}/{path}")).bearer_auth(token);
            if let Some(s) = cursor.as_str() {
                req = req.query(&[("cursor", s)]);
            }
            let mut page: V = req.send()?.error_for_status()?.json()?;
            rows.extend(page["results"].as_array().ok_or("响应格式异常")?.clone());
            cursor = page["next_cursor"].take();
            if cursor.is_null() {
                break;
            }
        }
        Ok(rows)
    };
    for item in q["queue"].as_array().ok_or("队列异常")? {
        let id = item["id"].as_str().ok_or("ID")?;
        let action = if item["done"] == true {
            "close"
        } else {
            "reopen"
        };
        if action == "close" {
            let task: V = client
                .get(format!("{base}/tasks/{id}"))
                .bearer_auth(token)
                .send()?
                .error_for_status()?
                .json()?;
            if task["due"]["date"] != item["due"] {
                return Err("任务日期已改变，请核对 Todoist 后重新连接".into());
            }
            if task["checked"] == true || task["is_completed"] == true {
                dispatch(json!({"op":"ack","item":item}))?;
                continue;
            }
        }
        client
            .post(format!("{base}/tasks/{id}/{action}"))
            .header("X-Request-Id", format!("pf-{}-{id}", item["key"]))
            .bearer_auth(token)
            .send()?
            .error_for_status()?;
        dispatch(json!({"op":"ack","item":item}))?;
    }
    let projects = get("projects")?;
    let sections = get("sections")?;
    let mut remote = get("tasks")?;
    let known = CORE
        .lock()
        .unwrap()
        .as_ref()
        .map(|c| c.s.tasks.clone())
        .unwrap_or_default();
    let active: std::collections::HashSet<String> = remote
        .iter()
        .filter_map(|t| t["id"].as_str().map(str::to_owned))
        .collect();
    for t in known
        .iter()
        .filter(|t| t["remote"] == true && t["done"] != true)
    {
        let id = t["id"].as_str().ok_or("缺少任务 ID")?;
        if active.contains(id) {
            continue;
        }
        let res = client
            .get(format!("{base}/tasks/{id}"))
            .bearer_auth(token)
            .send()?;
        if res.status() == reqwest::StatusCode::NOT_FOUND {
            continue;
        }
        let missing: V = res.error_for_status()?.json()?;
        if missing["is_deleted"] != true
            && (missing["checked"] == true || missing["is_completed"] == true)
        {
            remote.push(missing);
        }
    }
    let tasks:Vec<V>=remote.iter().map(|t|{
 let p=projects.iter().find(|p|p["id"]==t["project_id"]).unwrap_or(&V::Null);
 let sec=sections.iter().find(|p|p["id"]==t["section_id"]).unwrap_or(&V::Null);
 json!({"id":t["id"],"projectId":t["project_id"],"title":t["content"],"project":p["name"].as_str().unwrap_or("收件箱"),"color":p["color"],"section":sec["name"],"labels":t["labels"],"priority":t["priority"],"minutes":num(&t["duration"]["amount"])*if t["duration"]["unit"]=="day"{1440}else{1},"date":t["due"]["date"],"remote":true,"done":t["checked"]==true||t["is_completed"]==true})
 }).collect();
    let projects: Vec<_> = projects
        .iter()
        .filter(|p| tasks.iter().any(|t| t["projectId"] == p["id"]))
        .map(|p| {
            json!({
                "id": p["id"],
                "name": p["name"],
                "inbox": p["inbox_project"] == true
                    || p["is_inbox_project"] == true
                    || p["is_inbox"] == true
            })
        })
        .collect();
    Ok(json!({"tasks":tasks,"projects":projects}))
}
#[unsafe(no_mangle)]
pub unsafe extern "C" fn invoke(ptr: *const c_char) -> *mut c_char {
    let v = std::panic::catch_unwind(|| -> Result<V> {
        dispatch(serde_json::from_slice(
            unsafe { CStr::from_ptr(ptr) }.to_bytes(),
        )?)
    });
    let result = match v {
        Ok(Ok(v)) => v,
        Ok(Err(e)) => json!({"error":e.to_string()}),
        _ => json!({"error":"核心异常"}),
    };
    CString::new(result.to_string()).unwrap().into_raw()
}
#[unsafe(no_mangle)]
pub unsafe extern "C" fn release(ptr: *mut c_char) {
    drop(unsafe { CString::from_raw(ptr) })
}
#[test]
fn shutdown_pauses_without_resuming_or_committing_a_record() {
    let mut state = State::default();
    state.act(&json!({"op":"start","limit":300000}));
    state.advance(1200,1200);
    for _ in 0..2 {
        state.act(&json!({"op":"shutdown"}));
        assert_eq!(state.active["paused"],true);
        state.advance(500,1700);
        assert_eq!(state.active["ms"],1200);
        assert!(state.records.is_empty());
    }
    state.finish();
    state.act(&json!({"op":"shutdown"}));
    assert!(state.active.is_null());
    assert_eq!(state.records.len(),1);
}
#[test]
fn timing() {
    let mut s = State::default();
    s.act(&json!({"op":"start","limit":3000}));
    assert!(!s.advance(1500, 1500));
    s.act(&json!({"op":"pause"}));
    s.advance(2000, 3500);
    assert_eq!(s.active["ms"], 1500);
    s.act(&json!({"op":"pause"}));
    s.advance(30000, 33500);
    assert_eq!(s.active["paused"], true);
    s.act(&json!({"op":"pause"}));
    assert!(s.advance(1800, 35300));
    s.finish();
    s.act(&json!({"op":"end"}));
    assert_eq!(s.records.len(), 1);
    assert_eq!(s.records[0]["ms"], 3000);
}

#[test]
fn project_edits_do_not_touch_history_or_other_projects() {
    let mut s = State::default();
    let local = json!({"project":"Shared","id":"local"});
    s.tasks = vec![
        local.clone(),
        json!({"project":"Shared","remote":true,"projectId":"abc","id":"one"}),
        json!({"project":"Shared","remote":true,"projectId":"xyz","id":"two"}),
    ];
    s.records = vec![json!({"task":local})];
    s.act(&json!({"op":"local_project","old":"Shared","name":"Renamed"}));
    assert_eq!(s.tasks[0]["project"], "Renamed");
    assert_eq!(s.tasks[1]["project"], "Shared");
    s.act(&json!({"op":"local_project","old":"Renamed"}));
    assert_eq!(s.tasks.len(), 2);
    s.act(&json!({"op":"project_applied","id":"abc","name":"Remote"}));
    assert_eq!(s.tasks[0]["project"], "Remote");
    s.act(&json!({"op":"project_applied","id":"abc"}));
    assert_eq!(s.tasks.len(), 1);
    assert_eq!(s.tasks[0]["projectId"], "xyz");
    assert_eq!(s.records[0]["task"]["project"], "Shared");
}

#[test]
fn empty_remote_projects_are_not_synced() {
    let mut s = State::default();
    s.act(&json!({
        "op": "merge",
        "projects": [
            {"id": "has_tasks", "name": "Active"},
            {"id": "empty_proj", "name": "Empty"}
        ],
        "tasks": [
            {"id": "t1", "projectId": "has_tasks", "project": "Active", "remote": true, "done": false}
        ]
    }));
    assert_eq!(s.projects.len(), 1);
    assert_eq!(s.projects[0]["id"], "has_tasks");
}
