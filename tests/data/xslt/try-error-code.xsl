<?xml version="1.0" encoding="UTF-8"?>
<!-- err:code and err:description of fn:error with a code of its own: a namespace URI with a brace, no namespace, letters outside ASCII -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:err="http://www.w3.org/2005/xqt-errors" exclude-result-prefixes="#all">
  <xsl:template match="/">
    <out>
      <c><xsl:try><xsl:sequence select="error(QName('urn:my', 'my:E1'), 'text')"/><xsl:catch errors="*"><xsl:value-of select="namespace-uri-from-QName($err:code), local-name-from-QName($err:code), $err:description" separator="|"/></xsl:catch></xsl:try></c>
      <c><xsl:try><xsl:sequence select="error(QName('urn:{a}b', 'my:E1'), 'text')"/><xsl:catch errors="*"><xsl:value-of select="namespace-uri-from-QName($err:code), local-name-from-QName($err:code), $err:description" separator="|"/></xsl:catch></xsl:try></c>
      <c><xsl:try><xsl:sequence select="error(QName('', 'XPTY0004'), 'text')"/><xsl:catch errors="*"><xsl:value-of select="namespace-uri-from-QName($err:code), local-name-from-QName($err:code), $err:description" separator="|"/></xsl:catch></xsl:try></c>
      <c><xsl:try><xsl:sequence select="error(QName('http://www.w3.org/2005/xqt-errors', 'e:FOAR0001'), 'text')"/><xsl:catch errors="*"><xsl:value-of select="namespace-uri-from-QName($err:code), local-name-from-QName($err:code), $err:description" separator="|"/></xsl:catch></xsl:try></c>
      <c><xsl:try><xsl:sequence select="error(QName('urn:&#x4E2D;', 'my:F&#xE4;&#x4E2D;'), 'text')"/><xsl:catch errors="*"><xsl:value-of select="namespace-uri-from-QName($err:code), local-name-from-QName($err:code), $err:description" separator="|"/></xsl:catch></xsl:try></c>
    </out>
  </xsl:template>
</xsl:stylesheet>
