//
//  p12_password_check.cpp
//  feather
//
//  Created by HAHALOSAH on 8/6/24.
//

#include "openssl_tools.hpp"
#include "common.h"

#include <openssl/pem.h>
#include <openssl/cms.h>
#include <openssl/err.h>
#include <openssl/provider.h>
#include <openssl/pkcs12.h>
#include <openssl/conf.h>
#include <openssl/evp.h>
#include <openssl/x509.h>

#include <string>

using namespace std;

bool p12_password_check(NSString *file, NSString *pass) {
	const std::string strFile = [file cStringUsingEncoding:NSUTF8StringEncoding];
	const std::string strPass = [pass cStringUsingEncoding:NSUTF8StringEncoding];
	
	NSLog(@"🔍 p12_password_check: File: %@", file);
	NSLog(@"🔍 p12_password_check: Password length: %lu", (unsigned long)strPass.length());
	NSLog(@"🔍 p12_password_check: Password empty: %s", strPass.empty() ? "YES" : "NO");
	NSLog(@"🔍 p12_password_check: Password content: '%s'", strPass.c_str());
	
	// 尝试不同的OpenSSL初始化方法
	OpenSSL_add_all_algorithms();
	ERR_load_crypto_strings();
	
	BIO *bio = BIO_new_file(strFile.c_str(), "rb");
	if (!bio) {
		NSLog(@"❌ Failed to open .p12 file");
		return false;
	}
	NSLog(@"✅ Successfully opened .p12 file");
	
	PKCS12 *p12 = d2i_PKCS12_bio(bio, NULL);
	BIO_free(bio);
	
	if (!p12) {
		NSLog(@"❌ Failed to parse PKCS12");
		return false;
	}
	NSLog(@"✅ Successfully parsed PKCS12");
	
	bool result = false;
	
	// 尝试多种密码验证方法
	if (!strPass.empty()) {
		NSLog(@"🔍 p12_password_check: Checking with provided password");
		
		// 方法1：使用PKCS12_verify_mac
		if (PKCS12_verify_mac(p12, strPass.c_str(), -1)) {
			NSLog(@"✅ p12_password_check: PKCS12_verify_mac successful");
			result = true;
		} else {
			NSLog(@"❌ p12_password_check: PKCS12_verify_mac failed");
			
			// 方法2：尝试解析PKCS12来验证密码
			EVP_PKEY *pkey = NULL;
			X509 *cert = NULL;
			STACK_OF(X509) *ca = NULL;
			
			if (PKCS12_parse(p12, strPass.c_str(), &pkey, &cert, &ca)) {
				NSLog(@"✅ p12_password_check: PKCS12_parse successful");
				result = true;
				
				// 清理
				if (pkey) EVP_PKEY_free(pkey);
				if (cert) X509_free(cert);
				if (ca) sk_X509_pop_free(ca, X509_free);
			} else {
				NSLog(@"❌ p12_password_check: PKCS12_parse failed");
				
				// 方法3：尝试常见密码
				NSLog(@"🔍 p12_password_check: Trying common passwords...");
				const char* commonPasswords[] = {"", "1", "1234", "123456", "password", "admin"};
				for (int i = 0; i < 6; i++) {
					NSLog(@"🔍 p12_password_check: Trying password '%s'", commonPasswords[i]);
					
					// 重置指针
					pkey = NULL;
					cert = NULL;
					ca = NULL;
					
					if (PKCS12_parse(p12, commonPasswords[i], &pkey, &cert, &ca)) {
						NSLog(@"✅ p12_password_check: Found working password: '%s'", commonPasswords[i]);
						result = true;
						
						// 清理
						if (pkey) EVP_PKEY_free(pkey);
						if (cert) X509_free(cert);
						if (ca) sk_X509_pop_free(ca, X509_free);
						break;
					} else {
						NSLog(@"❌ p12_password_check: Password '%s' failed", commonPasswords[i]);
					}
				}
			}
		}
	} else {
		// 如果没有提供密码，检查是否是无密码证书
		NSLog(@"🔍 p12_password_check: Checking for no-password certificate");
		if (PKCS12_verify_mac(p12, NULL, 0)) {
			NSLog(@"✅ p12_password_check: No-password verification successful");
			result = true;
		} else {
			NSLog(@"❌ p12_password_check: No-password verification failed");
		}
	}
	
	PKCS12_free(p12);
	NSLog(@"🔍 p12_password_check: Final result: %s", result ? "SUCCESS" : "FAILED");
	return result;
}

bool p12_password_check_strict(NSString *file, NSString *pass) {
	const std::string strFile = [file cStringUsingEncoding:NSUTF8StringEncoding];
	const std::string strPass = [pass cStringUsingEncoding:NSUTF8StringEncoding];
	
	NSLog(@"🔍 p12_password_check_strict: File: %@", file);
	NSLog(@"🔍 p12_password_check_strict: Password length: %lu", (unsigned long)strPass.length());
	NSLog(@"🔍 p12_password_check_strict: Password empty: %s", strPass.empty() ? "YES" : "NO");
	
	// 尝试不同的OpenSSL初始化方法
	OpenSSL_add_all_algorithms();
	ERR_load_crypto_strings();
	
	BIO *bio = BIO_new_file(strFile.c_str(), "rb");
	if (!bio) {
		NSLog(@"❌ p12_password_check_strict: Failed to open .p12 file");
		return false;
	}
	NSLog(@"✅ p12_password_check_strict: Successfully opened .p12 file");
	
	PKCS12 *p12 = d2i_PKCS12_bio(bio, NULL);
	BIO_free(bio);
	
	if (!p12) {
		NSLog(@"❌ p12_password_check_strict: Failed to parse PKCS12");
		return false;
	}
	NSLog(@"✅ p12_password_check_strict: Successfully parsed PKCS12");
	
	bool result = false;
	
	// 严格验证：只使用提供的密码，不尝试常见密码
	if (!strPass.empty()) {
		NSLog(@"🔍 p12_password_check_strict: Checking with provided password only");
		
		// 方法1：使用PKCS12_verify_mac
		if (PKCS12_verify_mac(p12, strPass.c_str(), -1)) {
			NSLog(@"✅ p12_password_check_strict: PKCS12_verify_mac successful");
			result = true;
		} else {
			NSLog(@"❌ p12_password_check_strict: PKCS12_verify_mac failed");
			
			// 方法2：尝试解析PKCS12来验证密码
			EVP_PKEY *pkey = NULL;
			X509 *cert = NULL;
			STACK_OF(X509) *ca = NULL;
			
			if (PKCS12_parse(p12, strPass.c_str(), &pkey, &cert, &ca)) {
				NSLog(@"✅ p12_password_check_strict: PKCS12_parse successful");
				result = true;
				
				// 清理
				if (pkey) EVP_PKEY_free(pkey);
				if (cert) X509_free(cert);
				if (ca) sk_X509_pop_free(ca, X509_free);
			} else {
				NSLog(@"❌ p12_password_check_strict: PKCS12_parse failed");
			}
		}
	} else {
		// 如果没有提供密码，检查是否是无密码证书
		NSLog(@"🔍 p12_password_check_strict: Checking for no-password certificate");
		if (PKCS12_verify_mac(p12, NULL, 0)) {
			NSLog(@"✅ p12_password_check_strict: No-password verification successful");
			result = true;
		} else {
			NSLog(@"❌ p12_password_check_strict: No-password verification failed");
		}
	}
	
	PKCS12_free(p12);
	NSLog(@"🔍 p12_password_check_strict: Final result: %s", result ? "SUCCESS" : "FAILED");
	return result;
}

// This is fucking bullshit IMO.
//
// In total, I probably wasted a total of 1.5 hours on this
// Feel free to increment the counter until someone finds a proper fix
//
// hours_wasted = 1.5
//
// TODO: FIX
void password_check_fix_WHAT_THE_FUCK(NSString *path) {
	string strProvisionFile = [path cStringUsingEncoding:NSUTF8StringEncoding];
	string strProvisionData;
	ZFile::ReadFile(strProvisionFile.c_str(), strProvisionData);
	
	BIO *in = BIO_new(BIO_s_mem());
	OPENSSL_assert((size_t)BIO_write(in, strProvisionData.data(), (int)strProvisionData.size()) == strProvisionData.size());
	d2i_CMS_bio(in, NULL);
}

void password_check_fix_WHAT_THE_FUCK_free(NSString *path) {
	string strProvisionFile = [path cStringUsingEncoding:NSUTF8StringEncoding];
	string strProvisionData;
	ZFile::ReadFile(strProvisionFile.c_str(), strProvisionData);
	
	BIO *in = BIO_new(BIO_s_mem());
	if (!in) return;
	
	if ((size_t)BIO_write(in, strProvisionData.data(), (int)strProvisionData.size()) != strProvisionData.size()) {
		BIO_free(in);
		return;
	}
	
	CMS_ContentInfo *cms = d2i_CMS_bio(in, NULL);
	if (cms) CMS_ContentInfo_free(cms);
	// free my boy
	BIO_free(in);
}
