import json

from akouo_train.run import mark_done, run_dir, stage_done


def test_run_dir_writes_config_once(tmp_path):
    d = run_dir("v1", root=tmp_path)
    c1 = (d / "config.json").read_text()
    assert run_dir("v1", root=tmp_path) == d
    assert (d / "config.json").read_text() == c1
    assert json.loads(c1)["prompt_version"] == "p1"


def test_stage_markers(tmp_path):
    d = run_dir("v1", root=tmp_path)
    assert not stage_done(d, "build")
    mark_done(d, "build")
    assert stage_done(d, "build")
