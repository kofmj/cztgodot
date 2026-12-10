package gamedata

import (
	"os"
	"testing"
)

const swd4Ext = "/Users/kp/Desktop/czt/out/swd4_survey/ext" // 开发机的黑龙提取目录; 别的机器没有就跳过

// 黑龙只读浏览: 地图、事件代码、按事件文件分组的事件列表、指令表 (有 / 没有 scripts/ 两种)
func TestSWD4Browse(t *testing.T) {
	if _, err := os.Stat(swd4Ext + "/game/maps.json"); err != nil {
		t.Skip("没有黑龙提取数据")
	}
	s, err := OpenGame(swd4Ext, "swd4")
	if err != nil {
		t.Fatal(err)
	}
	ok := false
	for _, m := range s.Maps() {
		if m.ID == 12103 {
			ok = true
		}
	}
	if !ok {
		t.Fatal("地图列表里没有洛阳城 12103")
	}
	d, err := s.Map(12103)
	if err != nil || len(d.Npcs) == 0 {
		t.Fatalf("读 12103 失败: %v", err)
	}
	e, err := s.Event(2174)
	if err != nil || len(e.Code) == 0 {
		t.Fatalf("事件 2174: %v", err)
	}
	e2, err := s.eventFromFiles(2174)
	if err != nil || len(e2.Code) != len(e.Code) {
		t.Fatalf("没有索引时找事件 2174: %v", err)
	}
	chs, err := s.SWD4Chapters()
	if err != nil || len(chs) != 6 {
		t.Fatalf("黑龙事件分组应是 6 个事件文件: %d %v", len(chs), err)
	}
	found := false
	for _, c := range chs {
		for _, ev := range c.Events {
			if ev.ID == 2174 && ev.First != "" {
				found = true
			}
		}
	}
	if !found {
		t.Fatal("事件列表里没有 2174 或没有第一句对白")
	}
	ops, err := s.Opcodes()
	if err != nil || ops["add_money"].Name == "" || ops["if_flag_goto"].Operands == "" {
		t.Fatalf("指令表: %v", err)
	}
	if fb := s.opcodesFromEvents(); fb["add_money"].Count == 0 || fb["text"].Count == 0 {
		t.Fatal("退路指令表 (从事件里收集) 不对")
	}
	if n := s.Names(); n.People["2174"] == "" {
		t.Fatal("人名表没有 2174")
	}
}
