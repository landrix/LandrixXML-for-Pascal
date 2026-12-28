<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
<!-- white space around a computed lang -->
<xsl:output omit-xml-declaration="yes"/>
<xsl:template match="/">
<xsl:variable name="l" select="concat(' ', /*/@lang, ' ')"/>
<r><xsl:for-each select="'zon', '&#xE5;l', 'al'"><xsl:sort select="." lang="{$l}"/><xsl:value-of select="concat(., ' ')"/></xsl:for-each></r>
</xsl:template>
</xsl:stylesheet>
