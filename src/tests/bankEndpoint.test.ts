import { afterEach, describe, expect, it, vi } from 'vitest';
import { FinTSClient } from '../client.js';
import { FinTSConfig } from '../config.js';
import { Message } from '../message.js';
import type { HIKOMSegment } from '../segments/HIKOM.js';
import { registerSegments } from '../segments/registry.js';

registerSegments();

const CONFIGURED_URL = 'https://fints.example.org/fints';

const withLength = (body: string) => {
	const head = (length: number) =>
		`HNHBK:1:3+${String(length).padStart(12, '0')}+300+DIALOG1+1+DIALOG1:1'`;
	return head(head(0).length + body.length) + body;
};

const hikom = (...entries: string[]) => `HIKOM:5:4:4+280:12345678+1+${entries.join('+')}'`;

const initAnswer = (hikomSegment: string) =>
	withLength(
		"HIRMG:2:2+0020::Dialoginitialisierung erfolgreich.'" +
			"HIRMS:3:2:4+3920::Zugelassene Verfahren:942'" +
			"HIBPA:4:3:4+1+280:12345678+Example Bank+1+1+300'" +
			hikomSegment +
			"HIPINS:6:1:4+1+1+1+5:20:6:User:Customer:HKTAN:N'" +
			"HNHBS:7:1+1'",
	);

const endAnswer = withLength("HIRMG:2:2+0010::ok'HIRMS:3:2:3+0100::Dialog beendet.'HNHBS:4:1+2'");

function stubBank(hikomSegment: string): string[] {
	const urls: string[] = [];
	vi.stubGlobal('fetch', async (url: string, options: { body: string }) => {
		urls.push(String(url));
		const request = Buffer.from(options.body, 'base64').toString('latin1');
		const answer = request.includes("'HKEND:") ? endAnswer : initAnswer(hikomSegment);
		return new Response(Buffer.from(answer, 'latin1').toString('base64'));
	});
	return urls;
}

const newConfig = () =>
	FinTSConfig.forFirstTimeUse('PRODUCT', '1.0', CONFIGURED_URL, '12345678', 'user', '12345');

describe('the address the bank lists in HIKOM', () => {
	afterEach(() => {
		vi.unstubAllGlobals();
	});

	it('reads every entry of the segment', () => {
		const message = Message.decode(
			withLength(
				`HIRMG:2:2+0020::ok'${hikom('2:hbci.example.org', '3:https?://fints.example.org/other')}HNHBS:6:1+1'`,
			),
		);

		const comParams = message.findSegment<HIKOMSegment>('HIKOM')?.comParams;

		expect(comParams).toEqual([
			{ service: 2, address: 'hbci.example.org' },
			{ service: 3, address: 'https://fints.example.org/other' },
		]);
	});

	it('keeps the configured URL by default, even with an HTTPS entry', async () => {
		const urls = stubBank(hikom('2:hbci.example.org', '3:https?://fints.example.org/other'));
		const config = newConfig();
		const client = new FinTSClient(config);

		await client.synchronize();
		await client.synchronize();

		expect(config.bankingUrl).toBe(CONFIGURED_URL);
		expect(new Set(urls)).toEqual(new Set([CONFIGURED_URL]));
	});

	it('uses the HTTPS entry when followBankEndpoint is set', async () => {
		const urls = stubBank(hikom('2:hbci.example.org', '3:https?://fints.example.org/other'));
		const config = newConfig();
		config.followBankEndpoint = true;
		const client = new FinTSClient(config);

		await client.synchronize();
		await client.synchronize();

		expect(config.bankingUrl).toBe('https://fints.example.org/other');
		expect(urls.at(-1)).toBe('https://fints.example.org/other');
	});

	it('adds https:// to an HTTPS entry without a scheme when followBankEndpoint is set', async () => {
		stubBank(hikom('3:fints.example.org/other'));
		const config = newConfig();
		config.followBankEndpoint = true;

		await new FinTSClient(config).synchronize();

		expect(config.bankingUrl).toBe('https://fints.example.org/other');
	});

	it('ignores entries that are not for HTTPS when followBankEndpoint is set', async () => {
		stubBank(hikom('2:hbci.example.org'));
		const config = newConfig();
		config.followBankEndpoint = true;

		await new FinTSClient(config).synchronize();

		expect(config.bankingUrl).toBe(CONFIGURED_URL);
	});
});
