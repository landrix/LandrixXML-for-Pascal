<?xml version="1.0" encoding="UTF-8"?>
<!-- A document written by xsl:result-document and read in the same run; the
     file lies beside the output of the case. -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:err="http://www.w3.org/2005/xqt-errors" exclude-result-prefixes="err">
  <xsl:template match="/">
    <xsl:variable name="uri" select="resolve-uri('raw.xml', current-output-uri())"/>
    <out>
      <before><xsl:value-of select="doc-available($uri)"/></before>
      <xsl:result-document href="raw.xml"><x/></xsl:result-document>
      <available><xsl:value-of select="doc-available($uri)"/></available>
      <doc><xsl:try><xsl:copy-of select="doc($uri)"/><xsl:catch errors="*"><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch></xsl:try></doc>
      <document><xsl:try><xsl:copy-of select="document($uri)"/><xsl:catch errors="*"><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch></xsl:try></document>
      <source-document><xsl:try><xsl:source-document href="{$uri}"><xsl:copy-of select="."/></xsl:source-document><xsl:catch errors="*"><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch></xsl:try></source-document>
      <merge><xsl:try><xsl:merge><xsl:merge-source for-each-source="$uri" select="*"><xsl:merge-key select="name()"/></xsl:merge-source><xsl:merge-action><xsl:copy-of select="current-merge-group()"/></xsl:merge-action></xsl:merge><xsl:catch errors="*"><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch></xsl:try></merge>
    </out>
  </xsl:template>
</xsl:stylesheet>
