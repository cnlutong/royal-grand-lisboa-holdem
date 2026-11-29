import os from 'node:os';

export function getLanIpAddresses(): string[] {
  const interfaces = os.networkInterfaces();
  const ips: string[] = [];

  for (const [name, entries] of Object.entries(interfaces)) {
    if (!entries) continue;
    // Deprioritize virtual tunnel interfaces if real Wi-Fi/Ethernet exists
    const isVirtual = /utun|tun|tap|docker|veth|vmnet|bridge/i.test(name);
    for (const entry of entries) {
      if (entry.family === 'IPv4' && !entry.internal) {
        if (isVirtual) {
          ips.push(entry.address);
        } else {
          ips.unshift(entry.address);
        }
      }
    }
  }

  return Array.from(new Set(ips));
}

export function buildLanUrls(port: number): { urls: string[]; primaryUrl: string } {
  const ips = getLanIpAddresses();
  const urls = ips.map((ip) => `http://${ip}:${port}`);
  if (urls.length === 0) {
    urls.push(`http://localhost:${port}`);
  }
  return {
    urls,
    primaryUrl: urls[0],
  };
}
