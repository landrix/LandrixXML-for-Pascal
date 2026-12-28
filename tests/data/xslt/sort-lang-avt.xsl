<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
<!-- lang as an attribute value template, evaluated once with the focus of the instruction; regions and scripts do not matter; an empty value is the root order, an empty literal one is no lang -->
<xsl:output omit-xml-declaration="yes"/>
<xsl:template match="/">
<r>
  <xsl:for-each select="lists/list">
    <xsl:text>&#10;</xsl:text>
    <list lang="{@lang}">
      <xsl:for-each select="w"><xsl:sort select="." lang="{@lang}"/><xsl:value-of select="concat(., ' ')"/></xsl:for-each>
    </list>
  </xsl:for-each>
  <literal><xsl:for-each select="lists/list[1]/w"><xsl:sort select="." lang=""/><xsl:value-of select="concat(., ' ')"/></xsl:for-each></literal>
</r>
</xsl:template>
</xsl:stylesheet>
