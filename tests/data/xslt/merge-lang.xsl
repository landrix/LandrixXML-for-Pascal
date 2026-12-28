<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
<!-- xsl:merge with lang: the order and the equality of the merge keys are those of the language; an attribute value template with the same value -->
<xsl:output omit-xml-declaration="yes"/>
<xsl:variable name="lang" select="string(/*/@lang)"/>
<xsl:template match="/">
<r>
    <merge lang="{$lang}">
      <xsl:merge>
        <xsl:merge-source select="'Zug', '&#xC4;rger', 'a&#x308;rger', 'Ober'" sort-before-merge="yes"><xsl:merge-key select="." lang="{$lang}"/></xsl:merge-source>
        <xsl:merge-source select="'&#xE4;rger', 'Zug', 'arger'" sort-before-merge="yes"><xsl:merge-key select="." lang="{concat($lang, '')}"/></xsl:merge-source>
        <xsl:merge-action><g k="{current-merge-key()}"><xsl:value-of select="current-merge-group()"/></g></xsl:merge-action>
      </xsl:merge>
    </merge>
  <sorted>
    <xsl:merge>
      <xsl:merge-source select="'arger', '&#xC4;rger', 'ober', 'Zug'"><xsl:merge-key select="." lang="de" case-order="upper-first"/></xsl:merge-source>
      <xsl:merge-source select="'Arger', '&#xE4;rger', 'Ober'"><xsl:merge-key select="." lang=" de " case-order="upper-first"/></xsl:merge-source>
      <xsl:merge-action><g><xsl:value-of select="current-merge-group()"/></g></xsl:merge-action>
    </xsl:merge>
  </sorted>
  <default>
    <xsl:merge>
      <xsl:merge-source select="'a', 'A', 'b'"><xsl:merge-key select="." lang="de"/></xsl:merge-source>
      <xsl:merge-source select="'a', 'A', 'b'" default-collation="http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive"><xsl:merge-key select="." lang="de"/></xsl:merge-source>
      <xsl:merge-action><g><xsl:value-of select="current-merge-group()"/></g></xsl:merge-action>
    </xsl:merge>
    <xsl:merge>
      <xsl:merge-source select="'A', 'a', 'b'"><xsl:merge-key select="." lang="{$lang}" case-order="upper-first"/></xsl:merge-source>
      <xsl:merge-source select="'A', 'a', 'b'" default-collation="http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive"><xsl:merge-key select="." lang="{$lang}" case-order="upper-first"/></xsl:merge-source>
      <xsl:merge-action><g><xsl:value-of select="current-merge-group()"/></g></xsl:merge-action>
    </xsl:merge>
    <xsl:merge>
      <xsl:merge-source select="'A', 'a', 'b'"><xsl:merge-key select="." case-order="upper-first"/></xsl:merge-source>
      <xsl:merge-source select="'A', 'a', 'b'" default-collation="http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive"><xsl:merge-key select="." case-order="upper-first"/></xsl:merge-source>
      <xsl:merge-action><g><xsl:value-of select="current-merge-group()"/></g></xsl:merge-action>
    </xsl:merge>
  </default>
</r>
</xsl:template>
</xsl:stylesheet>
