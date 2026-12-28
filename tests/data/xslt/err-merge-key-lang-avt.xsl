<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
<!-- two merge keys with another computed lang (XTDE2210); the case counts -->
<xsl:output omit-xml-declaration="yes"/>
<xsl:template match="/">
<xsl:variable name="l" select="string(/*/@lang)"/>
<r><xsl:merge>
  <xsl:merge-source select="'a', 'b'"><xsl:merge-key select="." lang="{$l}"/></xsl:merge-source>
  <xsl:merge-source select="'a', 'b'"><xsl:merge-key select="." lang="{lower-case($l)}"/></xsl:merge-source>
  <xsl:merge-action><g/></xsl:merge-action>
</xsl:merge></r>
</xsl:template>
</xsl:stylesheet>
