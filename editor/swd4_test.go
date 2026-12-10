package main

import (
	"crypto/rand"
	"crypto/rsa"
	"crypto/x509"
	"encoding/json"
	"encoding/pem"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"czt/podtool/pod"
	"editor/internal/project"
)

// 黑龙的数据目录按游戏的规则找: [paths_swd4] (没有默认目录); 只有黑龙数据也认得出复刻工程
func TestGameDataDirSWD4(t *testing.T) {
	t.Setenv("HOME", t.TempDir()) // 不读写真正的用户设置
	root := t.TempDir()
	os.MkdirAll(filepath.Join(root, "godot"), 0o755)
	os.WriteFile(filepath.Join(root, "godot", "project.godot"), []byte("[application]\nconfig/name=\"测试工程\"\n"), 0o644)
	data := filepath.Join(t.TempDir(), "swd4_ext")
	os.MkdirAll(filepath.Join(data, "game"), 0o755)
	os.WriteFile(filepath.Join(data, "game", "maps.json"), []byte("{}"), 0o644)
	os.WriteFile(filepath.Join(data, "game", "names.json"), []byte(`{"people": {}, "items": {}}`), 0o644)
	if gameDataDir(root, "swd4") != "" || hasData(root, "swd4") {
		t.Fatal("没写 [paths_swd4] 时黑龙不该有数据目录")
	}
	os.WriteFile(filepath.Join(root, "godot", "local_paths.cfg"), []byte("[paths]\nextracted_dir=\"/不存在\"\n[paths_swd4]\nextracted_dir=\""+data+"\"\n"), 0o644)
	if got := gameDataDir(root, "swd4"); got != data {
		t.Fatalf("gameDataDir(swd4) = %q, 要 %q", got, data)
	}
	if hasData(root, "czt") || !hasData(root, "swd4") || !isGameRoot(root) {
		t.Fatal("只有黑龙数据时也应认出复刻工程")
	}
	a := &App{cfg: Config{GameRoot: root, Game: "swd4"}}
	st := a.GetStatus()
	if st.Game != "swd4" || !st.DataOK || len(st.Games) != 2 || st.Games[0].DataOK || !st.Games[1].DataOK {
		t.Fatalf("状态不对: %+v", st)
	}
	if _, err := a.ListItems(); err == nil {
		t.Fatal("黑龙的物品面板应返回「暂不支持」")
	}
}

// 黑龙方案: 新建写 target、手写的内容文件保存时原样保留、打包后包里 mod.json 带 target; 老方案没 target = 苍之涛
func TestSWD4ProjectNewSavePack(t *testing.T) {
	home := t.TempDir()
	t.Setenv("HOME", home)
	k, _ := rsa.GenerateKey(rand.Reader, 2048)
	kp := filepath.Join(home, "test_author.pem")
	os.WriteFile(kp, pem.EncodeToMemory(&pem.Block{Type: "RSA PRIVATE KEY", Bytes: x509.MarshalPKCS1PrivateKey(k)}), 0o600)
	t.Setenv("CZT_AUTHOR_KEY", kp)
	a := &App{}
	dir := filepath.Join(t.TempDir(), "swd4-test")
	p, err := a.NewProject(dir, project.Manifest{ID: "kp.swd4-test", Name: "黑龙测试", Author: "kp", Target: "swd4"})
	if err != nil {
		t.Fatal(err)
	}
	if !p.Raw() || a.game() != "swd4" {
		t.Fatalf("新建黑龙方案后应切到黑龙: raw=%v game=%s", p.Raw(), a.game())
	}
	var man map[string]any
	b, _ := os.ReadFile(filepath.Join(dir, "mod.json"))
	json.Unmarshal(b, &man)
	if man["target"] != "swd4" {
		t.Fatalf("mod.json 没写 target: %s", b)
	}
	// 作者手写的内容文件
	ev := `{"1": [[0, "add_money", 100], [2, "end"]]}`
	mp := `{"npcs": [{"id": "@npc:1", "name": "老伯", "act": 1017, "pos": [6700, 1076, 9900], "event": "@event:1", "flags": 8224}]}`
	os.WriteFile(filepath.Join(dir, "events.json"), []byte(ev), 0o644)
	os.MkdirAll(filepath.Join(dir, "maps"), 0o755)
	os.WriteFile(filepath.Join(dir, "maps", "12103.json"), []byte(mp), 0o644)
	p2, err := a.OpenProject(dir)
	if err != nil {
		t.Fatal(err)
	}
	p2.Manifest.Version = "0.2.0"
	if err := a.SaveProject(*p2); err != nil {
		t.Fatal(err)
	}
	if b, _ := os.ReadFile(filepath.Join(dir, "events.json")); string(b) != ev {
		t.Fatalf("保存后 events.json 被改了: %s", b)
	}
	if b, _ := os.ReadFile(filepath.Join(dir, "maps", "12103.json")); string(b) != mp {
		t.Fatalf("保存后 maps/12103.json 被改了: %s", b)
	}
	fs, _ := a.ListProjectFiles(*p2)
	if len(fs) != 2 || fs[0].Kind != "新事件" || !strings.HasPrefix(fs[1].Kind, "地图") {
		t.Fatalf("文件清单不对: %+v", fs)
	}
	if is := a.Validate(*p2); len(is) != 0 {
		t.Fatalf("校验不该有问题: %+v", is)
	}
	os.WriteFile(filepath.Join(dir, "items.json"), []byte("{坏的"), 0o644)
	if is := a.Validate(*p2); len(is) != 1 || is[0].Where != "items.json" {
		t.Fatalf("坏 JSON 应报错: %+v", is)
	}
	os.Remove(filepath.Join(dir, "items.json"))
	r, err := a.PackPod(*p2)
	if err != nil {
		t.Fatal(err)
	}
	data, _ := os.ReadFile(r.Path)
	u, err := pod.Unpack(data)
	if err != nil {
		t.Fatal(err)
	}
	var pm map[string]any
	json.Unmarshal(u.Files["mod.json"], &pm)
	if u.ID != "kp.swd4-test" || pm["target"] != "swd4" || pm["version"] != "0.2.0" || string(u.Files["events.json"]) != ev || string(u.Files["maps/12103.json"]) != mp {
		t.Fatalf("包内容不对: id=%s mod.json=%s 文件=%d", u.ID, u.Files["mod.json"], len(u.Files))
	}
	// 苍之涛: 新建不写 target (同老方案); 老方案没 target 按苍之涛
	cdir := filepath.Join(t.TempDir(), "czt-test")
	cp, err := a.NewProject(cdir, project.Manifest{ID: "kp.czt-test", Name: "苍之涛测试", Target: "czt"})
	if err != nil {
		t.Fatal(err)
	}
	b, _ = os.ReadFile(filepath.Join(cdir, "mod.json"))
	if strings.Contains(string(b), "target") || cp.Raw() || a.game() != "czt" {
		t.Fatalf("苍之涛方案不该写 target: %s", b)
	}
	if _, err := a.NewProject(filepath.Join(t.TempDir(), "x"), project.Manifest{ID: "kp.x", Name: "x", Target: "abc"}); err == nil {
		t.Fatal("不认识的 target 应拒绝")
	}
}
