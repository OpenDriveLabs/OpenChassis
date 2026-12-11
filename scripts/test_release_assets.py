import json
from pathlib import Path
import tempfile
import unittest
from release_assets import FILES, digest, synchronize


class ReleaseTest(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.directory = Path(temporary.name)
        self.sha = "a" * 40
        self.assets = []
        self.calls = []
        self.corrupt = False
        for name in FILES:
            (self.directory / name).write_bytes(name.encode())

    def service(self, command, path, *args):
        if command == "release":
            self.assertEqual(path, "upload")
            self.assertNotIn("--clobber", args)
            name = Path(args[1]).name
            self.calls.append(name)
            self.assets.append(dict(name=name, digest=digest(name.encode()), state="uploaded",
                                    size=len(name), id=len(self.assets)))
        elif "/commits/" in path:
            return json.dumps(dict(sha=self.sha))
        elif "/assets/" in path:
            return b'bad' if self.corrupt else self.assets[int(path.split("/")[-1])]["name"].encode()
        else:
            return json.dumps(dict(id=7, assets=self.assets, tag_name="v0.8.0", draft=False, published_at="now"))

    def publish(self, upload=True):
        return synchronize("test/repo", "v0.8.0", "a"*40, self.directory, upload, self.service)

    def test_resume_and_repeat(self):
        self.publish()
        self.assets.pop()
        self.calls.clear()
        self.publish()
        self.publish()
        self.assertEqual(self.calls, [FILES[-1]])

    def test_conflict_blocks_repair(self):
        self.publish()
        self.assets.pop()
        self.assets[0]["digest"] = "different"
        self.calls.clear()
        self.assertRaises(ValueError, self.publish)
        self.assertEqual(self.calls, [])

    def test_tag_moved(self):
        self.sha = "b"*40
        self.assertRaises(ValueError, self.publish)
        self.assertEqual(self.calls, [])

    def test_bad_download(self):
        self.corrupt = True
        self.assertRaises(ValueError, self.publish)

    def test_read_only(self):
        self.assertRaises(ValueError, self.publish, False)
        self.assertEqual(self.calls, [])


if __name__ == "__main__":
    unittest.main()
