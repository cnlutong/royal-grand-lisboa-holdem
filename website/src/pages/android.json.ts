import release from "../android.json";
import { minVersionCode } from "../android-policy.json";

export function GET() {
  if (
    !Number.isInteger(minVersionCode) ||
    minVersionCode < 0 ||
    minVersionCode > release.versionCode
  ) {
    throw new Error("Android 最低版本码必须是 0 到最新版本码之间的整数");
  }
  return Response.json({ ...release, minVersionCode });
}
