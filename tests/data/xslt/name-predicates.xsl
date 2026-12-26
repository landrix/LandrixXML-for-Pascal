<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:a="urn:a" exclude-result-prefixes="a">
  <xsl:output indent="yes"/>
  <xsl:variable name="copy"><a:x/><x/><z/><x/></xsl:variable>
  <xsl:variable name="names" select="'x', 'b:x'"/>
  <xsl:template match="/">
    <out>
      <xsl:for-each select="doc/node()">
        <node name="{name(.)}" same="{count(preceding-sibling::node()[name(.) = name(current())])}"
          local="{count(../node()[local-name(current()) = local-name()])}"
          other="{count(following-sibling::node()[name() != name(current())])}"/>
      </xsl:for-each>
      <mixed><xsl:value-of select="count((doc/* | $copy/*)[name() = 'x']), count((doc/node(), $copy/*, doc)[local-name() = $names])"/></mixed>
      <order><xsl:value-of select="count(doc/*[name() &lt; 'x']), count(doc/*['b' &lt;= name(.)])"/></order>
      <list><xsl:value-of select="count(doc/*[name() = $names]), count(doc/*[name() = ()]), count(doc/*[name(.) != $names])"/></list>
      <position><xsl:value-of select="count(doc/*[name() = 'x'][2]/preceding-sibling::*), count(doc/@*[name() = 'x'])"/></position>
      <old xsl:version="1.0"><xsl:value-of select="count(doc/*[name() = 'x'])"/>,<xsl:value-of select="count(doc/node()[name() = true()])"/>,<xsl:value-of select="count(doc/node()[local-name() = //y/@x])"/>,<xsl:value-of select="count(doc/node()[name() != 1])"/></old>
    </out>
  </xsl:template>
</xsl:stylesheet>
