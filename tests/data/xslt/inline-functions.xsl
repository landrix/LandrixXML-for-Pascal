<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" exclude-result-prefixes="xs f">
<!-- inline functions: captured global and local variables, attribute
     value templates, a stylesheet function and the focus passed as an
     argument, captured substrings, self-application -->
<xsl:variable name="g" select="10"/>
<xsl:variable name="h" select="function($x) { $x + $g }"/>
<xsl:function name="f:items"><xsl:for-each select="(1, 2)"><xsl:sequence select="current() * 2"/></xsl:for-each></xsl:function>
<xsl:template match="/">
<o>
<xsl:variable name="l" select="5"/>
<a v="{$h(1), function() { $l + $g }()}"/>
<b a="{function() {1}()}" b="{let $f := function($x) { $x * 2 } return $f(3)}"/>
<c><xsl:value-of select="function() { f:items() }()"/></c>
<xsl:for-each select="doc"><d><xsl:value-of select="function($n) { name($n) }(current())"/></d></xsl:for-each>
<xsl:analyze-string select="'ab'" regex="(a)"><xsl:matching-substring><e><xsl:value-of select="function() { regex-group(1) }()"/>|<xsl:value-of select="regex-group(1)"/></e></xsl:matching-substring></xsl:analyze-string>
<xsl:for-each select="1 to 3"><xsl:variable name="i" select="."/><xsl:variable name="k" select="function() { $i * 100 }"/><i><xsl:value-of select="$k()"/></i></xsl:for-each>
<s><xsl:value-of select="let $f := function($f, $k) { if ($k le 0) then 0 else $f($f, $k - 1) + 1 } return $f($f, 200)"/></s>
</o>
</xsl:template>
</xsl:stylesheet>
