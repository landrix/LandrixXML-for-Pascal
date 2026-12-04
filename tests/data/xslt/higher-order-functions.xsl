<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" exclude-result-prefixes="xs f">
<xsl:key name="k" match="a" use="@x"/>
<xsl:variable name="fn" select="'http://www.w3.org/2005/xpath-functions'"/>
<xsl:function name="f:add" as="xs:integer"><xsl:param name="a" as="xs:integer"/><xsl:param name="b" as="xs:integer"/><xsl:sequence select="$a + $b"/></xsl:function>
<xsl:template match="/">
<o>
<a><xsl:value-of select="function-lookup(QName('urn:f', 'add'), 2)(1, 2), empty(function-lookup(QName('urn:f', 'add'), 3))"/></a>
<b><xsl:value-of select="count(function-lookup(QName($fn, 'key'), 2)('k', '1'))"/></b>
<c><xsl:value-of select="function-lookup(QName($fn, 'system-property'), 1)('xsl:vendor') != ''"/></c>
<xsl:analyze-string select="'abc'" regex="(b)"><xsl:matching-substring><e><xsl:value-of select="'[', function-lookup(QName($fn, 'regex-group'), 1)(1), ']'"/></e></xsl:matching-substring></xsl:analyze-string>
<h><xsl:value-of select="for-each(1 to 3, f:add(?, 10)), filter(//a, function($a) { $a/@x = '2' })/@x, fold-left(1 to 4, 0, f:add#2)"/></h>
<i><xsl:value-of select="for-each(sort(//a, (), function($a) { -xs:integer($a/@x) }), function($a) { string($a/@x) }), function-lookup(QName($fn, 'current'), 0) instance of function(*)"/></i>
<j><xsl:value-of select="exists(function-lookup(QName($fn, 'document'), 1)), exists(function-lookup(QName($fn, 'format-number'), 2)), function-lookup(QName($fn, 'generate-id'), 1)(/) = generate-id(/)"/></j>
</o>
</xsl:template>
</xsl:stylesheet>
