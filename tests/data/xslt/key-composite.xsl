<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
<!-- xsl:key composite="yes" (XSLT 3.0 20.2.1): the whole value of use is one key value and key()
     takes its second argument as one value: the items in their order (b, e), a single item or none
     for a node with such a key (c, d), numbers by value whatever their type (g, h), not a string
     for a number (j), a key with NaN is found by no value (i), dates without a time zone in the
     implicit one (k, l), a sequence constructor instead of use (m), an array as its members (n),
     nodes atomized (o, p), inside the third argument (q), two declarations of one name (r) -->
<xsl:key name="name" match="emp" use="first, last" composite="yes"/>
<xsl:key name="num" match="emp" use="n ! xs:double(.)" composite="true"/>
<xsl:key name="date" match="emp" use="xs:date(d), xs:string(last)" composite=" 1 "/>
<xsl:key name="body" match="emp" composite="yes"><xsl:sequence select="string(last), string(first)"/></xsl:key>
<xsl:key name="two" match="emp" use="first, last" composite="yes"/>
<xsl:key name="two" match="ref" use="@first, @last" composite="yes"/>
<xsl:template match="/"><out>
<a><xsl:value-of select="key('name', ('Tim', 'Lee'))/@id"/></a>
<b><xsl:value-of select="key('name', ('Lee', 'Tim'))/@id"/></b>
<c><xsl:value-of select="key('name', 'Tim')/@id"/></c>
<d><xsl:value-of select="key('name', ())/@id"/></d>
<e><xsl:value-of select="count(key('name', ('Tim', 'Lee', 'x')))"/></e>
<g><xsl:value-of select="key('num', (1, 2))/@id"/></g>
<h><xsl:value-of select="key('num', (1.0, 2e0))/@id"/></h>
<i><xsl:value-of select="count(key('num', (number('NaN'), 2)))"/></i>
<j><xsl:value-of select="count(key('num', ('1', '2')))"/></j>
<k><xsl:value-of select="key('date', (xs:date('2026-01-01Z'), 'Lee'))/@id"/></k>
<l><xsl:value-of select="key('date', (xs:date('2026-01-01'), 'Lee'))/@id"/></l>
<m><xsl:value-of select="key('body', ('Lee', 'Tim'))/@id"/></m>
<n><xsl:value-of select="key('name', ['Tim', 'Lee'])/@id"/></n>
<o><xsl:value-of select="key('name', (staff/emp[1]/first, staff/emp[1]/last))/@id"/></o>
<p><xsl:value-of select="key('name', staff/ref/(@first, @last))/@id"/></p>
<q><xsl:value-of select="key('name', ('Tim', 'Lee'), staff/emp[4])/@id"/></q>
<r><xsl:value-of select="key('two', ('Ann', 'Lee'))/name()"/></r>
</out></xsl:template>
</xsl:stylesheet>
